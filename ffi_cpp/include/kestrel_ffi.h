/* Kestrel Rust Studio — Optional C/C++ FFI Bridge Header (C99 & C++) */
#ifndef KESTREL_FFI_H
#define KESTREL_FFI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define KESTREL_FFI_ABI_VERSION 1u

typedef struct KestrelFrameDesc {
    uint64_t frame_index;
    uint64_t pts_ms;
    uint32_t width;
    uint32_t height;
    int32_t  dma_buf_fd;
    uint64_t gpu_texture_id;
} KestrelFrameDesc;

typedef struct KestrelAudioBlock {
    uint32_t sample_rate;
    uint32_t channels;
    size_t   frame_count;
    float   *interleaved_pcm;
} KestrelAudioBlock;

uint32_t kestrel_abi_version(void);
int32_t  kestrel_decode_frame(const char *media_path, uint64_t frame_index, KestrelFrameDesc *out_frame);
int32_t  kestrel_process_audio_block(KestrelAudioBlock *block);
int32_t  kestrel_plugin_init(uint32_t host_abi_version);

#ifdef __cplusplus
}
#endif

#endif /* KESTREL_FFI_H */
