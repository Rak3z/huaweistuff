#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"
#include "colors.h"
#include <cstdio>
#include <iostream>
#include <cstdint>
uint8_t getClosestColorIdxFromUint32(uint32_t pixel) {
    // stb_image loads as RGBA in memory, which appears as ABGR in a uint32_t on little-endian
    unsigned char rgba[4];
    rgba[0] = (pixel >> 0) & 0xFF;  // R
    rgba[1] = (pixel >> 8) & 0xFF;  // G
    rgba[2] = (pixel >> 16) & 0xFF; // B
    rgba[3] = (pixel >> 24) & 0xFF; // A
    
    return getClosestColorIdx(rgba);
}

void saveCompressed(const char* filename, int w, int h, uint32_t* pixelBuffer) {
    FILE* f = fopen(filename, "wb");
    if (!f) {
        std::cerr << "Error: Could not open file for writing" << std::endl;
        return;
    }
    
    fwrite(&w, sizeof(int), 1, f);
    fwrite(&h, sizeof(int), 1, f);
    
    for (int i = 0; i < w * h; i += 2) {
        uint8_t p1 = getClosestColorIdxFromUint32(pixelBuffer[i]);
        uint8_t p2 = (i + 1 < w * h) ? getClosestColorIdxFromUint32(pixelBuffer[i+1]) : 0;
        uint8_t packed = (p1 << 4) | (p2 & 0x0F);
        fputc(packed, f);
    }
    
    fclose(f);
}

int main() {
    int width, height, channels;
    unsigned char *data = stbi_load("img/monke.jpg", &width, &height, &channels, 4);
    if (!data) {
        std::cerr << "Error: Could not load image" << std::endl;
        return 1;
    }
    uint32_t *pixelBuffer = reinterpret_cast<uint32_t*>(data);
    saveCompressed("image.bin", width, height, pixelBuffer);
    std::cout << "Archivo guardado exitosamente!" << std::endl;
    std::cout << "Dimensiones: " << width << "x" << height << std::endl;
    std::cout << "Peso original: " << (width * height * 4) / 1024 << " KB" << std::endl;
    std::cout << "Peso comprimido: " << (8 + width * height / 2) / 1024 << " KB" << std::endl;
    std::cout << "Ratio de compresión: " << (float)(width * height * 4) / (8 + width * height / 2) << "x" << std::endl;
    
    stbi_image_free(data);
    return 0;
}
