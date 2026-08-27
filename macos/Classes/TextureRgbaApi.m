//
//  TextureRgbaApi.m
//  texture_rgba_renderer
//
//  Created by kingtous on 2023/2/19.
//

#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>
#import "texture_rgba_renderer/texture_rgba_renderer-Swift.h"

#if __cplusplus
extern "C" {
#endif
    
/// Keep the same name with Windows.
void FlutterRgbaRendererPluginOnRgba(void* texture_rgba_ptr, const uint8_t* buffer, int len, int width, int height, int stride_align) {
    TextRgba* texture_rgba = (__bridge TextRgba *)(texture_rgba_ptr);
    [texture_rgba markFrameAvaliableRawWithBuffer:buffer len:len width:width height:height stride_align: stride_align];
}

/// Zero-copy: takes ownership of one retain on `pixel_buffer` (a
/// CVPixelBufferRef) and releases it after the texture has taken what it
/// needs.
void FlutterRgbaRendererPluginOnPixelBuffer(void* texture_rgba_ptr, void* pixel_buffer) {
    TextRgba* texture_rgba = (__bridge TextRgba *)(texture_rgba_ptr);
    CVPixelBufferRef buf = (CVPixelBufferRef)pixel_buffer;
    [texture_rgba markPixelBufferAvailableWithPixbuf:buf];
    CVPixelBufferRelease(buf);
}

#if __cplusplus
} //Extern C
#endif
