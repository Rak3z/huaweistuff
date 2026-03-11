//these are definitions on colors i will use, for now im using cattpuccin frappe colors
#define BASE     0x00303446 
#define MANTLE   0x00292c3c 
#define SURFACE0 0x00414559 
#define SURFACE1 0x0051576d 
#define SURFACE2 0x00626880 
#define TEXTCOLOR 0x00c6d0f5 
#define ROSEWATER 0x00f2d5cf 
#define LAVENDER 0x00babbf1 
#define RED      0x00e78284 
#define PEACH    0x00ef9f76 
#define YELLOW   0x00e5c890 
#define GREEN    0x00a6d189 
#define TEAL     0x0081c8be 
#define BLUE     0x008caaee 
#define MAUVE    0x00ca9ee6 
#define FLAMINGO 0x00eebebe 

#include <cstdint>
#include <vector>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cmath>

struct Color { uint8_t r, g, b; };

const Color frappe16[16] = {
    {(0x303446 >> 16) & 0xFF, (0x303446 >> 8) & 0xFF, 0x303446 & 0xFF},
    {(0x292c3c >> 16) & 0xFF, (0x292c3c >> 8) & 0xFF, 0x292c3c & 0xFF},
    {(0x414559 >> 16) & 0xFF, (0x414559 >> 8) & 0xFF, 0x414559 & 0xFF},
    {(0x51576d >> 16) & 0xFF, (0x51576d >> 8) & 0xFF, 0x51576d & 0xFF},
    {(0x626880 >> 16) & 0xFF, (0x626880 >> 8) & 0xFF, 0x626880 & 0xFF},
    {(0xc6d0f5 >> 16) & 0xFF, (0xc6d0f5 >> 8) & 0xFF, 0xc6d0f5 & 0xFF},
    {(0xf2d5cf >> 16) & 0xFF, (0xf2d5cf >> 8) & 0xFF, 0xf2d5cf & 0xFF},
    {(0xbabbf1 >> 16) & 0xFF, (0xbabbf1 >> 8) & 0xFF, 0xbabbf1 & 0xFF},
    {(0xe78284 >> 16) & 0xFF, (0xe78284 >> 8) & 0xFF, 0xe78284 & 0xFF},
    {(0xef9f76 >> 16) & 0xFF, (0xef9f76 >> 8) & 0xFF, 0xef9f76 & 0xFF},
    {(0xe5c890 >> 16) & 0xFF, (0xe5c890 >> 8) & 0xFF, 0xe5c890 & 0xFF},
    {(0xa6d189 >> 16) & 0xFF, (0xa6d189 >> 8) & 0xFF, 0xa6d189 & 0xFF},
    {(0x81c8be >> 16) & 0xFF, (0x81c8be >> 8) & 0xFF, 0x81c8be & 0xFF},
    {(0x8caaee >> 16) & 0xFF, (0x8caaee >> 8) & 0xFF, 0x8caaee & 0xFF},
    {(0xca9ee6 >> 16) & 0xFF, (0xca9ee6 >> 8) & 0xFF, 0xca9ee6 & 0xFF},
    {(0xeebebe >> 16) & 0xFF, (0xeebebe >> 8) & 0xFF, 0xeebebe & 0xFF}
};  

uint8_t getClosestColorIdx(unsigned char* pixelRGBA) {
    uint8_t r = pixelRGBA[0];
    uint8_t g = pixelRGBA[1];
    uint8_t b = pixelRGBA[2];
    uint8_t bestIdx = 0;
    int minDist = INT32_MAX;
    for(int i = 0; i < 16; ++i) {
        int dr = (int)r - (int)frappe16[i].r;
        int dg = (int)g - (int)frappe16[i].g;
        int db = (int)b - (int)frappe16[i].b;
        int dist = (dr * dr) + (dg * dg) + (db * db);
        if(dist < minDist) {
            minDist = dist;
            bestIdx = i;
        }
    }
    return bestIdx;
}

bool saveCompressed(const char* filename, unsigned char* rgbaData, int w, int h) {
    FILE* f = fopen(filename, "wb");
    if (!f) return false;
    fwrite(&w, sizeof(int), 1, f);
    fwrite(&h, sizeof(int), 1, f);
    for (int i = 0; i < w * h; i += 2) {
        uint8_t idx1 = getClosestColorIdx(&rgbaData[i * 4]);
        uint8_t idx2 = (i + 1 < w * h) ? getClosestColorIdx(&rgbaData[(i + 1) * 4]) : 0;
        uint8_t packed = (idx1 << 4) | (idx2 & 0x0F);
        fputc(packed, f);
    }
    fclose(f);
    return true;
}

uint32_t* loadCompressed(const char* filename, int &w, int &h) {
    FILE* f = fopen(filename, "rb");
    if (!f) return nullptr;
    fread(&w, sizeof(int), 1, f);
    fread(&h, sizeof(int), 1, f);
    uint32_t* buffer = new uint32_t[w * h];
    for (int i = 0; i < w * h; i += 2) {
        int c = fgetc(f);
        if (c == EOF) break;
        uint8_t packed = (uint8_t)c;
        uint8_t idx1 = (packed >> 4) & 0x0F;
        uint8_t idx2 = packed & 0x0F;
        if (i < w * h) {
            Color col = frappe16[idx1];
            buffer[i] = 0xFF000000 | (uint32_t(col.r) << 16) | (uint32_t(col.g) << 8) | uint32_t(col.b);
        }
        if (i + 1 < w * h) {
            Color col = frappe16[idx2];
            buffer[i + 1] = 0xFF000000 | (uint32_t(col.r) << 16) | (uint32_t(col.g) << 8) | uint32_t(col.b);
        }
    }
    return buffer;
}
