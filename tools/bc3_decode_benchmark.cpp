#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

#include "texture/bcdecode.h"

namespace {

std::vector<uint8_t> MakeBc3Image(int width, int height) {
  const size_t blocks = static_cast<size_t>((width + 3) / 4) *
                        static_cast<size_t>((height + 3) / 4);
  std::vector<uint8_t> compressed(blocks * 16);
  for (size_t block = 0; block < blocks; ++block) {
    uint8_t* dst = compressed.data() + block * 16;
    dst[0] = 255;
    dst[1] = 0;
    for (int i = 0; i < 6; ++i)
      dst[2 + i] = static_cast<uint8_t>(block >> (i % 3));
    const uint16_t c0 = static_cast<uint16_t>(0xF800u | (block & 0x1Fu));
    const uint16_t c1 = static_cast<uint16_t>(0x07E0u | (block & 0x3Fu));
    dst[8] = static_cast<uint8_t>(c0);
    dst[9] = static_cast<uint8_t>(c0 >> 8);
    dst[10] = static_cast<uint8_t>(c1);
    dst[11] = static_cast<uint8_t>(c1 >> 8);
    for (int i = 12; i < 16; ++i)
      dst[i] = static_cast<uint8_t>((block * 17 + i) & 0xFF);
  }
  return compressed;
}

bool SelfTest() {
  // BC3: opaque alpha, red color endpoint selected for every texel.
  const uint8_t block[16] = {255, 0, 0, 0, 0, 0, 0, 0,
                             0x00, 0xF8, 0xE0, 0x07, 0, 0, 0, 0};
  std::vector<uint8_t> decoded(4 * 4 * 4, 0);
  const int consumed = BcnDecode(decoded.data(), static_cast<int>(decoded.size()),
                                  block, sizeof(block), 4, 4, 3,
                                  BcnDecoderFormatRGBA, 0);
  if (consumed != 16) return false;
  for (int pixel = 0; pixel < 16; ++pixel) {
    const uint8_t expected[4] = {255, 0, 0, 255};
    if (std::memcmp(decoded.data() + pixel * 4, expected, 4) != 0)
      return false;
  }
  return true;
}

void Measure(int size) {
  const auto compressed = MakeBc3Image(size, size);
  std::vector<uint8_t> rgba(static_cast<size_t>(size) * size * 4);
  const auto start = std::chrono::steady_clock::now();
  const int consumed = BcnDecode(
      rgba.data(), static_cast<int>(rgba.size()), compressed.data(),
      static_cast<int>(compressed.size()), size, size, 3,
      BcnDecoderFormatRGBA, 0);
  const auto elapsed = std::chrono::duration<double, std::milli>(
      std::chrono::steady_clock::now() - start);
  uint64_t checksum = 0;
  for (uint8_t byte : rgba) checksum = (checksum * 131) + byte;
  const size_t rgbaBytes = rgba.size();
  std::printf("BC3 %dx%d: %.3f ms, rgba_bytes=%zu, rgba_mib=%.1f, "
              "compressed_bytes=%zu, peak_working_bytes=%zu, consumed=%d, "
              "checksum=%llu\n",
              size, size, elapsed.count(), rgbaBytes,
              static_cast<double>(rgbaBytes) / (1024.0 * 1024.0),
              compressed.size(), rgbaBytes + compressed.size(), consumed,
              static_cast<unsigned long long>(checksum));
}

}  // namespace

int main(int argc, char** argv) {
  if (!SelfTest()) {
    std::fprintf(stderr, "BC3 correctness self-test failed\n");
    return EXIT_FAILURE;
  }
  if (argc == 2 && std::strcmp(argv[1], "--self-test") == 0) {
    std::puts("BC3 correctness self-test passed");
    return EXIT_SUCCESS;
  }
  if (argc != 1) {
    std::fprintf(stderr, "usage: %s [--self-test]\n", argv[0]);
    return EXIT_FAILURE;
  }
  for (int size : {1024, 2048, 4096}) Measure(size);
  return EXIT_SUCCESS;
}
