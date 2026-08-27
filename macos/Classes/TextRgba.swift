//
//  TextRgba.swift
//  texture_rgba_renderer
//
//  Created by kingtous on 2023/2/17.
//

import Foundation
import FlutterMacOS
import CoreVideo
import VideoToolbox

@objc public class TextRgba: NSObject, FlutterTexture {
    public var textureId: Int64 = -1
    private var registry: FlutterTextureRegistry?
    private var data: CVPixelBuffer?
    private var width: Int = 0
    private var height: Int = 0
    private let queue = DispatchQueue(label: "text_rgba_sync_queue")
    
    public static func new(registry: FlutterTextureRegistry?) -> TextRgba {
        let textRgba = TextRgba()
        textRgba.registry = registry
        textRgba.textureId = registry?.register(textRgba) ?? -1
        return textRgba
    }
    
    public func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
        queue.sync {
            if (data == nil) {
                return nil
            }
            return Unmanaged.passRetained(data!)
        }
    }

    private func _markFrameAvaliable(buffer: UnsafePointer<UInt8>, len: Int, width: Int, height: Int, stride_align: Int) -> Bool {
        var pixelBufferCopy: CVPixelBuffer?
        // macOS only support 32BGRA currently.
        let dict: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
            kCVPixelBufferOpenGLCompatibilityKey as String: true,
            // https://developer.apple.com/forums/thread/712709
            kCVPixelBufferBytesPerRowAlignmentKey as String: 64
        ]
        let result = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, dict as CFDictionary, &pixelBufferCopy)
        guard result == kCVReturnSuccess else {
            return false
        }

        CVPixelBufferLockBaseAddress(pixelBufferCopy!, [])
        let ptr = CVPixelBufferGetBaseAddress(pixelBufferCopy!)!
        memcpy(ptr, buffer, len)
        CVPixelBufferUnlockBaseAddress(pixelBufferCopy!, [])
        self.data = pixelBufferCopy
        self.width = width
        self.height = height
        if textureId != -1 && self.data != nil {
            registry?.textureFrameAvailable(textureId)
            return true
        } else {
            return false
        }
    }

    @objc public func markFrameAvaliableRaw(buffer: UnsafePointer<UInt8>, len: Int, width: Int, height: Int, stride_align: Int) -> Bool {
        queue.sync {
            _markFrameAvaliable(buffer: buffer, len: len, width: width, height: height, stride_align: stride_align)
        }
    }
    
    
    // Zero-copy path: the caller hands over a decoded CVPixelBuffer (any
    // format VideoToolbox produces, typically NV12). Flutter's macOS embedder
    // composites 32BGRA only, so other formats are converted on the fly with a
    // VTPixelTransferSession into an IOSurface-backed pooled buffer - no CPU
    // pixel work either way.
    private var transferSession: VTPixelTransferSession?
    private var bgraPool: CVPixelBufferPool?
    private var bgraPoolSize: (Int, Int) = (0, 0)

    private func toBGRA(_ src: CVPixelBuffer) -> CVPixelBuffer? {
        if CVPixelBufferGetPixelFormatType(src) == kCVPixelFormatType_32BGRA {
            return src
        }
        let w = CVPixelBufferGetWidth(src)
        let h = CVPixelBufferGetHeight(src)
        if transferSession == nil {
            VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &transferSession)
        }
        guard let session = transferSession else { return nil }
        if bgraPool == nil || bgraPoolSize != (w, h) {
            let attrs: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: w,
                kCVPixelBufferHeightKey as String: h,
                kCVPixelBufferMetalCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            ]
            var pool: CVPixelBufferPool?
            CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs as CFDictionary, &pool)
            bgraPool = pool
            bgraPoolSize = (w, h)
        }
        guard let pool = bgraPool else { return nil }
        var dst: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &dst) == kCVReturnSuccess,
              let out = dst else { return nil }
        guard VTPixelTransferSessionTransferImage(session, from: src, to: out) == noErr else {
            return nil
        }
        return out
    }

    @objc public func markPixelBufferAvailable(pixbuf: CVPixelBuffer) -> Bool {
        queue.sync {
            guard let bgra = toBGRA(pixbuf) else { return false }
            self.data = bgra
            self.width = CVPixelBufferGetWidth(bgra)
            self.height = CVPixelBufferGetHeight(bgra)
            if textureId != -1 {
                registry?.textureFrameAvailable(textureId)
                return true
            }
            return false
        }
    }

    @objc public func markFrameAvaliable(data: Data, width: Int, height: Int, stride_align: Int) -> Bool {
        data.withUnsafeBytes { buffer in
            markFrameAvaliableRaw(
                buffer: buffer.baseAddress!.assumingMemoryBound(to: UInt8.self),
                len: data.count,
                width: width,
                height: height,
                stride_align: stride_align)
        }
    }
}


