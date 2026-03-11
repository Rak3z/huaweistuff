#include <windows.h>
#include <windowsx.h>
#include <stdint.h>
#include "./colors.h"
#include <string>

#define W_WIDTH 800
#define	W_HEIGHT 600

uint32_t background_buffer[W_WIDTH * W_HEIGHT];
uint32_t ui_buffer[W_WIDTH * W_HEIGHT];
uint32_t debug_buffer[W_WIDTH * W_HEIGHT];
uint32_t current_buffer[W_WIDTH * W_HEIGHT];
bool textMode = false;
std::string inputBuffer = ""; 

int convert_coordinates(int x_axis, int y_axis);

void draw_text_to_buffer(const char* text, int x_center, int y_center, uint32_t color, uint32_t* buffer) {
    HDC hdc = CreateCompatibleDC(NULL);
    BITMAPINFO bmi = {0};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = W_WIDTH;
    bmi.bmiHeader.biHeight = -W_HEIGHT; // Top-down
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    void* bits;
    HBITMAP hBitmap = CreateDIBSection(hdc, &bmi, DIB_RGB_COLORS, &bits, NULL, 0);
    SelectObject(hdc, hBitmap);
    HFONT hFont = CreateFontA(30, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE, DEFAULT_CHARSET, 
                             OUT_OUTLINE_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY, 
                             VARIABLE_PITCH, "Consolas");
    SelectObject(hdc, hFont);
    SetTextColor(hdc, TEXTCOLOR);
    SetBkMode(hdc, TRANSPARENT);

    int screen_x = x_center + (W_WIDTH / 2);
    int screen_y = (W_HEIGHT / 2) - y_center;

    RECT rect = { screen_x - 150, screen_y - 15, screen_x + 150, screen_y + 15 };
    DrawTextA(hdc, text, -1, &rect, DT_CENTER | DT_SINGLELINE | DT_VCENTER);

    uint32_t* src = (uint32_t*)bits;
    for (int i = 0; i < W_WIDTH * W_HEIGHT; i++) {
        if (src[i] != 0) buffer[i] = color; 
    }

    DeleteObject(hBitmap);
    DeleteObject(hFont);
    DeleteDC(hdc);
}


struct Drawable_Object {
    int xm, ym;
    uint32_t color;
};

struct Drawable_Rectangle : Drawable_Object {
    int width;
    int height;
    int thickness;
    void (*onclick)(int); 
	Drawable_Rectangle ();
    Drawable_Rectangle(int x_center, int y_center, int w, int h, int t, uint32_t c) {
        xm = x_center;
        ym = y_center;
        width = w;
        height = h;
        thickness = t;
        color = c;
    }
    void Draw(uint32_t* buffer) {
        int x_start = xm - (width / 2);
        int y_start = ym - (height / 2);
        for (int i = 0; i < height; i++) {
            for (int j = 0; j < width; j++) {
                bool is_edge = (j < thickness) || (j >= width - thickness) || 
                               (i < thickness) || (i >= height - thickness);
                if (is_edge) {
                    int curr_x = x_start + j;
                    int curr_y = y_start + i; 
                    int index = convert_coordinates(curr_x, curr_y);
                    if (index != -1) {
                        buffer[index] = color;
                    }
                }
            }
        }
    }
	bool is_inside(int xCheck, int yCheck){
        int x_start = xm - (width / 2);
        int y_start = ym - (height / 2);
		if(x_start < xCheck && x_start + width > xCheck){
			if(y_start < yCheck && y_start + height> yCheck){
				return true;
			}
		}
		return false;
	}
};


LRESULT CALLBACK WindowProcess(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_DESTROY) { PostQuitMessage(0); return 0; }
    if (msg == WM_PAINT) {
        PAINTSTRUCT ps;
        HDC hdc = BeginPaint(hwnd, &ps);
        BITMAPINFO bmi = {0};
        bmi.bmiHeader.biSize = sizeof(bmi.bmiHeader);
        bmi.bmiHeader.biWidth = W_WIDTH;
        bmi.bmiHeader.biHeight = -W_HEIGHT; 
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = BI_RGB;

        StretchDIBits(hdc, 0, 0, W_WIDTH, W_HEIGHT, 0, 0, W_WIDTH, W_HEIGHT, 
                      current_buffer, &bmi, DIB_RGB_COLORS, SRCCOPY);
        
        EndPaint(hwnd, &ps);
        return 0;
    }
    return DefWindowProc(hwnd, msg, wp, lp);
}

/*
 * the idea in this function is to convert from a local coordinate system to an global 
 * coordinate system regarding the buffers for a specific pixel for example if its 0,0
 * then it will pop in the exact middle of the screen, from then positive goes right and upwards.

 input would be the coordinates in the following system
       2
       1	
 -2,-1,0,1,2
      -1
      -2

 outputs the position in the screen buffer array for that pixel
*/
int convert_coordinates(int x_axis, int y_axis) {
    int half_height = W_HEIGHT / 2;
    int half_width  = W_WIDTH / 2;
    int screen_x = x_axis + half_width;
    int screen_y = half_height - y_axis;
    int buffer_index = (screen_y * W_WIDTH) + screen_x;
    return buffer_index;
}


void clean_buffer(uint32_t* buffer) {
    memset(buffer, 0, W_WIDTH * W_HEIGHT * sizeof(uint32_t));
}

//joins two buffers
//inyects all non-clean pixels from buffer2 into buffer1
void compose_layers(uint32_t* buffer1 ,uint32_t* buffer2) {
    int total_pixels = W_WIDTH * W_HEIGHT;

    for (int i = 0; i < total_pixels; i++) {
        uint32_t top_pixel = buffer2[i];
        if (top_pixel != 0x00000000) {
            buffer1[i] = top_pixel;
        } 
    }
}

int main() {
    int w,h;
    uint32_t* importedBuffer = loadCompressed("image.bin", w, h);
    for(int i = 0; i < W_WIDTH*W_HEIGHT; i++) {
	if (w*h> i){
            background_buffer[((i/w)*W_WIDTH) + i%w] = importedBuffer[i];
	}	
	ui_buffer[i] = 0x00000000;
    }
	Drawable_Rectangle UI_TEST(0,0,100,100,2,GREEN);
	UI_TEST.Draw(ui_buffer);
    compose_layers(background_buffer, ui_buffer);
    compose_layers(current_buffer, background_buffer);
    
    // Window Setup (Boilerplate)
    HINSTANCE inst = GetModuleHandle(NULL);
    WNDCLASS wc = {0};
    wc.lpfnWndProc = WindowProcess; 
    wc.hInstance = inst; 
    wc.lpszClassName = "My_class";
    RegisterClass(&wc);
    HWND hwnd = CreateWindow("My_class", "TITLE?", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 
                             CW_USEDEFAULT, CW_USEDEFAULT, W_WIDTH, W_HEIGHT, NULL, NULL, inst, NULL);

    MSG msg = {0};
    bool running = true;
    while (running) {
        while (PeekMessage(&msg, NULL, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT) running = false;
		if (msg.message == WM_KEYDOWN) {
			if (msg.wParam == 'I' && !textMode) {
				textMode = true;
				inputBuffer = ""; // Reset text
				clean_buffer(debug_buffer); // Clear previous drawings
			} else if (msg.wParam == VK_ESCAPE) {
				textMode = false;
			} else if (msg.wParam == VK_BACK && !inputBuffer.empty()) {
				inputBuffer.pop_back();
			}
		}
		if (msg.message == WM_CHAR && textMode) {
			char c = (char)msg.wParam;
			if (c >= 32) {
				inputBuffer += c;
			}
		}
		if (msg.message == WM_LBUTTONDOWN) {
			compose_layers(current_buffer, background_buffer);
			int xPos = GET_X_LPARAM(msg.lParam); 
			int yPos = GET_Y_LPARAM(msg.lParam);
			xPos = xPos - (W_WIDTH / 2);
			yPos = (W_HEIGHT / 2) - yPos;

			Drawable_Rectangle click_shower(xPos,yPos,10,10,2,MANTLE);
			if (UI_TEST.is_inside(xPos,yPos)){
				click_shower.color = GREEN;
			} else{
				click_shower.color = RED;
			}
			click_shower.Draw(debug_buffer);
			compose_layers(current_buffer, debug_buffer);
		}
		TranslateMessage(&msg);
		DispatchMessage(&msg);
		}
		memcpy(current_buffer, background_buffer, sizeof(current_buffer));
		if (textMode) {
			Drawable_Rectangle textBox(0, 100, 400, 60, 3, GREEN);
			textBox.Draw(current_buffer);
			draw_text_to_buffer(inputBuffer.c_str(), 0, 100, TEXTCOLOR, current_buffer);
			if (inputBuffer=="Love"){
				textBox.color=FLAMINGO;
				textBox.Draw(current_buffer);
			}
		} else {
			compose_layers(current_buffer, debug_buffer);
		}

		InvalidateRect(hwnd, NULL, FALSE);
	}
    return 0;
}

