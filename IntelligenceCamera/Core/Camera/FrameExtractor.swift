import AVFoundation
import CoreImage
import UIKit
import Vision

struct ExtractedFrame: Sendable {
    let jpegData: Data
    let faceCount: Int
    let lumaSignature: Double
}

final class FrameExtractor: @unchecked Sendable {
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    func extractJPEG(
        from sampleBuffer: CMSampleBuffer,
        maxDimension: Int,
        jpegQuality: Double,
        isFrontCamera: Bool
    ) -> ExtractedFrame? {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else {
            return nil
        }

        var ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        // Standard portrait camera buffer is rotated 90° clockwise relative to upright portrait UI.
        let orientation: CGImagePropertyOrientation = isFrontCamera ? .leftMirrored : .right
        ciImage = ciImage.oriented(orientation)

        let extent = ciImage.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        let targetMax = CGFloat(max(256, min(maxDimension, 1280)))
        let longerSide = max(extent.width, extent.height)
        if longerSide > targetMax {
            let scale = targetMax / longerSide
            ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            return nil
        }

        let faceCount = detectFaceCount(in: cgImage)
        let luma = estimateAverageLuma(in: ciImage)

        let uiImage = UIImage(cgImage: cgImage)
        let quality = min(max(jpegQuality, 0.35), 0.92)
        guard let jpegData = uiImage.jpegData(compressionQuality: quality) else {
            return nil
        }

        return ExtractedFrame(jpegData: jpegData, faceCount: faceCount, lumaSignature: luma)
    }

    func compressImage(_ image: UIImage, maxDimension: Int = 1024, jpegQuality: Double = 0.75) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }

        let longer = max(size.width, size.height)
        let target = CGFloat(maxDimension)
        let outputImage: UIImage

        if longer > target {
            let scale = target / longer
            let newSize = CGSize(width: size.width * scale, height: size.height * scale)
            let renderer = UIGraphicsImageRenderer(size: newSize)
            outputImage = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }
        } else {
            outputImage = image
        }

        return outputImage.jpegData(compressionQuality: min(max(jpegQuality, 0.4), 0.92))
    }

    private func detectFaceCount(in cgImage: CGImage) -> Int {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
            return request.results?.count ?? 0
        } catch {
            return 0
        }
    }

    private func estimateAverageLuma(in image: CIImage) -> Double {
        let extent = image.extent
        guard let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: image,
                kCIInputExtentKey: CIVector(cgRect: extent)
            ]
        ), let output = filter.outputImage else {
            return 0.5
        }

        var bitmap = [UInt8](repeating: 0, count: 4)
        ciContext.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let r = Double(bitmap[0]) / 255.0
        let g = Double(bitmap[1]) / 255.0
        let b = Double(bitmap[2]) / 255.0
        return 0.299 * r + 0.587 * g + 0.114 * b
    }
}
