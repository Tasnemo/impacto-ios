#include "../spritesheet.h"

namespace Impacto {
namespace Effects {

class BlurEffect {
 public:
  void Render(int iterations);
  void Init();

  BlurEffect();
  ~BlurEffect();
  BlurEffect(const BlurEffect&) = delete;
  BlurEffect& operator=(const BlurEffect&) = delete;
  BlurEffect(BlurEffect&&) = delete;
  BlurEffect& operator=(BlurEffect&&) = delete;

 private:
  Sprite BlurSprite;
};

inline BlurEffect Blur;

}  // namespace Effects
}  // namespace Impacto
