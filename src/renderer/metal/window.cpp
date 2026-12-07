#include "window.h"

#include "../renderer.h"
#include "../../log.h"

#include <cstdlib>

namespace Impacto::Metal {

void MetalWindow::Init() {
  if (IsInit) return;
  IsInit = true;
  if (!SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMEPAD) ||
      !CreateSDLWindow(SDL_WINDOW_METAL)) {
    ImpLog(LogLevel::Fatal, LogChannel::General,
           "Metal window creation failed: {:s}\n", SDL_GetError());
    Shutdown();
    std::exit(EXIT_FAILURE);
  }
  View = SDL_Metal_CreateView(SDLWindow);
  if (!View) {
    ImpLog(LogLevel::Fatal, LogChannel::General,
           "SDL Metal view creation failed: {:s}\n", SDL_GetError());
    Shutdown();
    std::exit(EXIT_FAILURE);
  }
  ActualGraphicsApi = GfxApi_Metal;
  UpdateDimensions();
}

void MetalWindow::SetDimensions(int width, int height, int msaa,
                                float renderScale) {
  MsaaCount = msaa;
  RenderScale = renderScale;
  if (SDLWindow) SDL_SetWindowSize(SDLWindow, width, height);
  UpdateDimensions();
}

void MetalWindow::UpdateDimensions() {
  WindowDimensionsChanged = WindowWidth != lastWidth ||
                            WindowHeight != lastHeight;
  SDL_GetWindowSizeInPixels(SDLWindow, &WindowWidth, &WindowHeight);
  DpiScale = SDL_GetWindowDisplayScale(SDLWindow);
  lastWidth = WindowWidth;
  lastHeight = WindowHeight;
}

void MetalWindow::SwapRTs() {}
void MetalWindow::Update() { UpdateDimensions(); }
void MetalWindow::Draw() {}

void MetalWindow::Shutdown() {
  if (View) {
    SDL_Metal_DestroyView(View);
    View = nullptr;
  }
  if (SDLWindow) {
    SDL_DestroyWindow(SDLWindow);
    SDLWindow = nullptr;
  }
  if (IsInit) SDL_Quit();
  IsInit = false;
}

}  // namespace Impacto::Metal
