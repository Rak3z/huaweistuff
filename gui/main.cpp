#include <cstdio>
#include <vector>
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"
#include "colors.h"
#include <iostream>
#include <cstdint>

int main() {
    std::cout << "Leyendo archivo comprimido para verificar..." << std::endl;
    int w, h;
    uint32_t* myPixels = loadCompressed("image.bin", w, h);
    if (myPixels) {
        std::cout << "Imagen cargada: " << w << "x" << h << std::endl;
        uint32_t p = myPixels[0];
	for(int i= 0; i<=512*512;i++){
		std::cout<<std::hex<<myPixels[i]<<std::dec;
		if(i%512==0){
			std::cout<<std::endl;
		}
	}
        std::cout << "Primer pixel reconstruido: 0x" << std::hex << p << std::dec << std::endl;
        delete[] myPixels; 
    }
    return 0;
}

