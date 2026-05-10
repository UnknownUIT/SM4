import http.server
import socketserver
import json
import subprocess
import re
import os

PORT = 2002
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SM4_BIN = os.path.join(BASE_DIR, "web") 
HTML_PATH = os.path.join(BASE_DIR, "index.html")

def pkcs7_pad(data_bytes):
    pad_len = 16 - (len(data_bytes) % 16)
    return data_bytes + bytes([pad_len] * pad_len)

def pkcs7_unpad(data_bytes):
    if not data_bytes: return data_bytes
    pad_len = data_bytes[-1]
    if 0 < pad_len <= 16:
        if data_bytes[-pad_len:] == bytes([pad_len] * pad_len):
            return data_bytes[:-pad_len]
    return data_bytes

class SM4Handler(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/':
            self.send_response(200)
            self.send_header('Content-type', 'text/html; charset=utf-8')
            self.end_headers()
            try:
                with open(HTML_PATH, 'rb') as f:
                    self.wfile.write(f.read())
            except FileNotFoundError:
                self.wfile.write(b"Loi: Khong tim thay file index.html cung thu muc!")
        else:
            self.send_error(404)

    def do_POST(self):
        if self.path == '/api/sm4':
            content_length = int(self.headers['Content-Length'])
            post_data = self.rfile.read(content_length)
            data = json.loads(post_data)

            key = (data.get('key') or '').strip().upper().replace(' ','')
            text_input = data.get('text', '')
            mode = (data.get('mode') or 'e').strip()
            data_format = (data.get('format') or 'text').strip() 

            if not re.fullmatch(r'[0-9A-F]{32}', key):
                self.reply_json({'error': 'Key phai la 32 ky tu hex (16 bytes)'}, 400)
                return
            if not text_input and mode == 'e':
                self.reply_json({'error': 'Chua nhap du lieu'}, 400)
                return

            blocks_to_process = []
            
            if mode == 'e':
                if data_format == 'text':
                    b_data = text_input.encode('utf-8')
                else: # hex
                    clean_hex = text_input.replace(' ', '').replace('\n', '').upper()
                    if not re.fullmatch(r'[0-9A-F]*', clean_hex):
                        self.reply_json({'error': 'Plaintext Hex khong hop le (chi gom 0-9, A-F)'}, 400)
                        return
                    b_data = bytes.fromhex(clean_hex)
                
                b_padded = pkcs7_pad(b_data)
                for i in range(0, len(b_padded), 16):
                    blocks_to_process.append(b_padded[i:i+16].hex().upper())
            else:
                ct_hex = text_input.strip().upper().replace(' ', '').replace('\n', '')
                if len(ct_hex) % 32 != 0 or not re.fullmatch(r'[0-9A-F]+', ct_hex):
                    self.reply_json({'error': 'Ciphertext de giai ma phai la chuoi hex co do dai chia het cho 32'}, 400)
                    return
                for i in range(0, len(ct_hex), 32):
                    blocks_to_process.append(ct_hex[i:i+32])

            out_blocks = []
            
            for block in blocks_to_process:
                cmd = ['sudo', SM4_BIN, key, block]
                if mode == 'd':
                    cmd.append('d')

                try:
                    r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
                    if r.returncode != 0:
                        self.reply_json({'error': r.stderr.strip() or 'FPGA error'}, 500)
                        return
                    out = json.loads(r.stdout)
                    out_blocks.append(out['ct']) 
                except subprocess.TimeoutExpired:
                    self.reply_json({'error': 'Timeout - FPGA khong phan hoi'}, 504)
                    return
                except Exception as e:
                    self.reply_json({'error': str(e)}, 500)
                    return

            if mode == 'e':
                final_result = "".join(out_blocks)
            else:
                plain_hex = "".join(out_blocks)
                try:
                    b_plain_padded = bytes.fromhex(plain_hex)
                    b_plain = pkcs7_unpad(b_plain_padded)
                    
                    if data_format == 'text':
                        try:
                            final_result = b_plain.decode('utf-8')
                        except UnicodeDecodeError:
                            final_result = b_plain.hex().upper() + "\n(Loi: Khong the chuyen thanh UTF-8, hien thi dang Hex)"
                    else:
                        final_result = b_plain.hex().upper()
                except Exception:
                    final_result = plain_hex + " (Loi xu ly du lieu)"

            self.reply_json({'result': final_result, 'mode': mode, 'format': data_format})
        else:
            self.send_error(404)

    def reply_json(self, data, status=200):
        self.send_response(status)
        self.send_header('Content-type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps(data).encode('utf-8'))

if __name__ == '__main__':
    print("=== SM4 FPGA Web Server ===")
    os.system("hostname -I | awk '{print \"Truy cap: http://\" $1 \":2002\"}'")
    socketserver.TCPServer.allow_reuse_address = True 
    with socketserver.TCPServer(("0.0.0.0", PORT), SM4Handler) as httpd:
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\nDa tat server.")
            httpd.server_close()