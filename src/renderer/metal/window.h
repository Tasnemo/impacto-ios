#pragma once

#include "../window.h"

#include <SDL3/SDL_metal.h>

namespace Impacto::Metal {

class MetalWindow final : public BaseWindow {
 public:
  void Init() override;
  void SetDimensions(int width, int height, int msaa,
                     float renderScale) override;
  void SwapRTs() override;
  void Update() override;
  void Draw() override;
  void Shutdown() override;

  SDL_MetalView View = nullptr;

 private:
  void UpdateDimensions() override;
};

}  // namespace Impacto::Metal
