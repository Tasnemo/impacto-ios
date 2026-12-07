#pragma once

#include "../spritesheet.h"

namespace Impacto {
namespace Effects {

class MosaicEffect {
 public:
  MosaicEffect();
  ~MosaicEffect();
  MosaicEffect(const MosaicEffect&) = delete;
  MosaicEffect& operator=(const MosaicEffect&) = delete;
  MosaicEffect(MosaicEffect&&) = delete;
  MosaicEffect& operator=(MosaicEffect&&) = delete;

  void Init();

  void Render(float tileSize);

 private:
  Sprite CaptureSprite;
};

inline MosaicEffect Mosaic;

}  // namespace Effects
}  // namespace Impacto
