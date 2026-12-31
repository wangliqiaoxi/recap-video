import Foundation
import AVFoundation
import ImageIO
let asset=AVURLAsset(url:URL(fileURLWithPath:CommandLine.arguments[1]))
print(asset.duration.seconds,asset.tracks(withMediaType:.video)[0].naturalSize,asset.tracks(withMediaType:.audio).count)
let track=asset.tracks(withMediaType:.video)[0]
precondition(track.naturalSize==CGSize(width:1080,height:1920) && abs(track.nominalFrameRate-30)<0.01)
precondition(abs(asset.duration.seconds*30-Double(CommandLine.arguments[2])!)<1)
precondition(asset.tracks(withMediaType:.audio).count==Int(CommandLine.arguments[3])!)
if let audio=asset.tracks(withMediaType:.audio).first {
 precondition(abs(audio.timeRange.duration.seconds-asset.duration.seconds)<0.05)
}
let gen=AVAssetImageGenerator(asset:asset)
gen.maximumSize=CGSize(width:180,height:320)
gen.requestedTimeToleranceAfter = .zero
gen.requestedTimeToleranceBefore = .zero
let rows=(CommandLine.arguments.count-5+8)/9
let cg=CGContext(data:nil,width:1620,height:rows*320,bitsPerComponent:8,bytesPerRow:6480,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
for (i,s) in CommandLine.arguments.dropFirst(5).enumerated(){
 let img=try gen.copyCGImage(at:CMTime(seconds:Double(s)!,preferredTimescale:600),actualTime:nil)
 cg.draw(img,in:CGRect(x:i%9*180,y:(rows-1-i/9)*320,width:180,height:320))
}
let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:CommandLine.arguments[4]) as CFURL,"public.jpeg" as CFString,1,nil)!
CGImageDestinationAddImage(dest,cg.makeImage()!,nil)
CGImageDestinationFinalize(dest)
