#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>

#define SM4_BASE    0xB0010000
#define DMA_BASE    0xB0000000
#define MAP_SIZE    0x10000

#define REG_CTRL    0x00
#define REG_STATUS  0x04
#define REG_KEY0    0x08
#define REG_KEY1    0x0C
#define REG_KEY2    0x10
#define REG_KEY3    0x14

#define DMA_MM2S_CR  0x00
#define DMA_MM2S_SR  0x04
#define DMA_MM2S_SA  0x18
#define DMA_MM2S_LEN 0x28
#define DMA_S2MM_CR  0x30
#define DMA_S2MM_SR  0x34
#define DMA_S2MM_DA  0x48
#define DMA_S2MM_LEN 0x58

#define TX_PHYS  0x10000000
#define RX_PHYS  0x10010000

volatile uint32_t *sm4_map;
volatile uint32_t *dma_map;
volatile uint8_t  *tx_buf;
volatile uint8_t  *rx_buf;
int mem_fd;

void sm4_write(uint32_t off, uint32_t v) { sm4_map[off/4] = v; }
uint32_t sm4_read(uint32_t off)            { return sm4_map[off/4]; }
void dma_write(uint32_t off, uint32_t v)  { dma_map[off/4] = v; }
uint32_t dma_read(uint32_t off)            { return dma_map[off/4]; }

// -- Load key vào SM4 IP --------------------------------------
int sm4_load_key(const uint8_t *key, uint8_t enc_dec) {
    uint32_t k3 = ((uint32_t)key[0]<<24)|((uint32_t)key[1]<<16)|((uint32_t)key[2]<<8)|key[3];
    uint32_t k2 = ((uint32_t)key[4]<<24)|((uint32_t)key[5]<<16)|((uint32_t)key[6]<<8)|key[7];
    uint32_t k1 = ((uint32_t)key[8]<<24)|((uint32_t)key[9]<<16)|((uint32_t)key[10]<<8)|key[11];
    uint32_t k0 = ((uint32_t)key[12]<<24)|((uint32_t)key[13]<<16)|((uint32_t)key[14]<<8)|key[15];
    sm4_write(REG_KEY0, k0);
    sm4_write(REG_KEY1, k1);
    sm4_write(REG_KEY2, k2);
    sm4_write(REG_KEY3, k3);
    sm4_write(REG_CTRL, (enc_dec & 1) | (1 << 1));
    int t = 200000;
    while (!(sm4_read(REG_STATUS) & 1))
        if (--t == 0) { fprintf(stderr, "Key expansion timeout!\n"); return -1; }
    return 0;
}

// -- DMA transfer 1 block 16 byte ----------------------------
int dma_transfer(uint32_t src, uint32_t dst, uint32_t len) {
    dma_write(DMA_MM2S_CR, 0x4); usleep(1000);
    dma_write(DMA_S2MM_CR, 0x4); usleep(1000);

    dma_write(DMA_S2MM_CR,  0x1);
    dma_write(DMA_S2MM_DA,  dst);
    dma_write(DMA_S2MM_LEN, len);

    dma_write(DMA_MM2S_CR,  0x1);
    dma_write(DMA_MM2S_SA,  src);
    dma_write(DMA_MM2S_LEN, len);

    int t = 1000000;
    while (!(dma_read(DMA_S2MM_SR) & 0x1000))
        if (--t == 0) { fprintf(stderr, "DMA timeout! SR=0x%08X\n", dma_read(DMA_S2MM_SR)); return -1; }
    return 0;
}

// -- Mã hóa / Giai mã 1 block ------------------------------
int sm4_process(const uint8_t *pt, uint8_t *ct) {
    for (int i = 0; i < 16; i++) tx_buf[i] = pt[15 - i];
    for (int i = 0; i < 16; i++) rx_buf[i] = 0;
    if (dma_transfer(TX_PHYS, RX_PHYS, 16) != 0) return -1;
    for (int i = 0; i < 16; i++) ct[i] = rx_buf[15 - i];
    return 0;
}

// -- Hàm chuyen Hex string thành Byte array ----------------
void hex2bin(const char* hex, uint8_t* bin) {
    for(int i = 0; i < 16; i++) {
        sscanf(&hex[i*2], "%2hhx", &bin[i]);
    }
}

int main(int argc, char *argv[]) {
    // Kiem tra tham so truyen vao tu server.py (argv[1]=key, argv[2]=pt, argv[3]=mode)
    if (argc < 3) {
        fprintf(stderr, "Thieu tham so! Dung: ./main <key_32hex> <pt_32hex> [d/e]\n");
        return 1;
    }

    uint8_t key[16], pt[16], ct[16];
    hex2bin(argv[1], key);
    hex2bin(argv[2], pt);

    // Kiem tra che do (mac dinh la ma hoa '0', giai ma la '1')
    uint8_t mode = 0; 
    char mode_char = 'e';
    if (argc >= 4 && argv[3][0] == 'd') {
        mode = 1;
        mode_char = 'd';
    }

    // Mo mem de mapping
    mem_fd = open("/dev/mem", O_RDWR | O_SYNC);
    if (mem_fd < 0) { fprintf(stderr, "Khong the mo /dev/mem\n"); return -1; }

    sm4_map = mmap(NULL, MAP_SIZE, PROT_READ|PROT_WRITE, MAP_SHARED, mem_fd, SM4_BASE);
    dma_map = mmap(NULL, MAP_SIZE, PROT_READ|PROT_WRITE, MAP_SHARED, mem_fd, DMA_BASE);
    tx_buf  = mmap(NULL, 256,      PROT_READ|PROT_WRITE, MAP_SHARED, mem_fd, TX_PHYS);
    rx_buf  = mmap(NULL, 256,      PROT_READ|PROT_WRITE, MAP_SHARED, mem_fd, RX_PHYS);

    if (sm4_map==MAP_FAILED || dma_map==MAP_FAILED || tx_buf==MAP_FAILED || rx_buf==MAP_FAILED) {
        fprintf(stderr, "mmap that bai!\n"); return -1;
    }

    // Thuc thi SM4
    if (sm4_load_key(key, mode) != 0) {
        fprintf(stderr, "Loi ghi Key vao FPGA\n"); return -1;
    }
    if (sm4_process(pt, ct) != 0) {
        fprintf(stderr, "Loi DMA qua FPGA\n"); return -1;
    }

    // In ket qua ra dang JSON de server.py hung lay
    printf("{\"ct\": \"");
    for(int i = 0; i < 16; i++) {
        printf("%02X", ct[i]);
    }
    printf("\", \"mode\": \"%c\"}\n", mode_char);

    // Don dep bo nho
    munmap((void*)tx_buf,  256);
    munmap((void*)rx_buf,  256);
    munmap((void*)sm4_map, MAP_SIZE);
    munmap((void*)dma_map, MAP_SIZE);
    close(mem_fd);

    return 0;
}