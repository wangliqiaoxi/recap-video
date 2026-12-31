import AVFoundation
import AppKit
import CoreImage
let W=1080,H=1920,rate=30
let bounds=CGRect(x:0,y:0,width:W,height:H)
let videoURL=URL(fileURLWithPath:CommandLine.arguments[1])
let writer=try AVAssetWriter(outputURL:videoURL,fileType:.mp4)
writer.shouldOptimizeForNetworkUse=true
let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:W,AVVideoHeightKey:H,AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:11800000,AVVideoMaxKeyFrameIntervalKey:30]])
let attr:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:W,kCVPixelBufferHeightKey as String:H,kCVPixelBufferIOSurfacePropertiesKey as String:[:]]
let pix=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attr)
writer.add(input)
guard writer.startWriting() else {fatalError("\(String(describing:writer.error))")}
writer.startSession(atSourceTime:.zero)
let color=CGColorSpace(name:CGColorSpace.sRGB)!
let context=CIContext(options:[.cacheIntermediates:false, .workingColorSpace:NSNull()])
struct Shot:Decodable {
 let start:Double,end:Double,fade:Double,n:Int,src:Double,x:Double,speed:Double,text:String,sub:String
 let f:String,v:Bool,fit:Bool,ending:String
}
let shots=try JSONDecoder().decode([Shot].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2])))
let gold=NSColor(srgbRed:1,green:0.814,blue:0.37,alpha:1)

func label(_ shot:Shot,closing:Bool=false)->CIImage {
 let cg=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:W*4,space:color,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
 cg.textMatrix = .identity
 func type(_ s:String,_ face:String,_ size:CGFloat,_ tracking:CGFloat,_ tint:NSColor = .white)->NSAttributedString {
  NSAttributedString(string:s,attributes:[.font:NSFont(name:face,size:size) ?? NSFont.systemFont(ofSize:size,weight:.semibold), .foregroundColor:tint,.kern:tracking])
 }
 @discardableResult func draw(_ text:NSAttributedString,_ baseline:CGFloat,_ left:CGFloat?=nil)->CGFloat {
  let line=CTLineCreateWithAttributedString(text)
  let width=CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))
  let scale=min(1,(left==nil ? 1010:920)/max(1,width))
  cg.saveGState()
  cg.scaleBy(x:scale,y:scale)
  cg.textPosition=CGPoint(x:(left ?? (1080-width*scale)/2)/scale,y:baseline/scale)
  CTLineDraw(line,cg)
  cg.restoreGState()
  return width
 }
 let parts=shot.text.components(separatedBy:" · ")

 let city=NSMutableAttributedString(string:"")
 for (i,s) in parts.prefix(2).enumerated() {
  let en=s.first?.isASCII ?? false
  if i==1 {city.append(type("  ·  ","Figtree-Bold",59,0))}
  if en {
   city.append(type(s,"Figtree-Bold",65,0.4))
  } else {
   city.append(type(s,"PingFangSC-Semibold",60,2))
  }
 }
 if closing {
  draw(type(shot.ending,"Figtree-SemiBold",65,9),934)
 }else if !shot.sub.isEmpty || !shot.text.isEmpty {
  let g=CGGradient(colorsSpace:color,colors:[CGColor(gray:0,alpha:0.64),CGColor(gray:0,alpha:0.48),CGColor(gray:0,alpha:0)] as CFArray,locations:[0,0.42,1])!
  cg.drawLinearGradient(g,start:CGPoint(x:0,y:1920),end:CGPoint(x:0,y:parts.count==3 ? 1350:1410),options:[])
  cg.setShadow(offset:CGSize(width:0,height:-2),blur:7,color:CGColor(gray:0,alpha:0.65))
  if !shot.sub.isEmpty {
   cg.setFillColor(gold.cgColor)
  cg.fill(CGRect(x:68,y:1727,width:54,height:6))
  draw(type(shot.sub,"Figtree-Bold",41,1.8),1712,141)
  }
  draw(city,shot.sub.isEmpty ? 1690:1618,65)
  if parts.count>=3 {
   draw(type(parts.dropFirst(2).joined(separator:" · "),"Figtree-Medium",45,1.0),1554,68)
  }
 }
 return CIImage(cgImage:cg.makeImage()!)
}
func photo(_ url:URL)->CIImage{
 let source=CGImageSourceCreateWithURL(url as CFURL,nil)!
 let pic=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceThumbnailMaxPixelSize:3200,kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary)!
 return CIImage(cgImage:pic)
}
func panel(_ orig:CIImage,_ scale:CGFloat,_ x:CGFloat,_ y:CGFloat)->CIImage {
 let r=orig.extent
 return orig.transformed(by:CGAffineTransform(a:scale,b:0,c:0,d:scale,tx:(1080-r.width*scale)*x-r.minX*scale,ty:y-r.midY*scale))
}
func backdrop(_ im:CIImage)->CIImage {
 im.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:["inputRadius":48]).cropped(to:bounds).applyingFilter("CIExposureAdjust",parameters:["inputEV":-1.8])
}

func ease(_ v:Double)->Double {
 let x=min(1,max(0,v))
 return x*x*(3-2*x)
}
func fit(_ orig:CIImage,_ zoom:Double,_ x:Double)->CIImage{
 let r=orig.extent
 let scale=max(1080/r.width,1920/r.height)*zoom
 let dx=(1080-r.width*scale)*x,dy=(1920-r.height*scale)*0.5
 return orig.transformed(by:CGAffineTransform(a:scale,b:0,c:0,d:scale,tx:dx-scale*r.minX,ty:dy-scale*r.minY)).cropped(to:bounds)
}
func time(_ sec:Double)->CMTime{CMTime(seconds:sec,preferredTimescale:60000)}
func render(_ shot:Shot,_ end:Double) throws {
 let url=URL(fileURLWithPath:shot.f)
 let first=Int((shot.start*30).rounded()),last=Int((end*30).rounded())
 var transform=CGAffineTransform.identity
 var reader:AVAssetReader?,output:AVAssetReaderTrackOutput?,sample:CMSampleBuffer?,next:CMSampleBuffer?
 var picture:CIImage?
 if shot.v{
  let asset=AVURLAsset(url:url)
  let track=asset.tracks(withMediaType:.video)[0]
  transform=track.preferredTransform
  // AV track matrices use top-left coordinates, CI uses bottom-left.
  transform.b = -transform.b
  transform.c = -transform.c
  reader=try AVAssetReader(asset:asset)
  let o=AVAssetReaderTrackOutput(track:track,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
  output=o; reader!.add(o)
  reader!.timeRange=CMTimeRange(start:time(shot.src),duration:time((shot.fade-shot.start)*shot.speed+0.1))
  guard reader!.startReading() else{fatalError("reader \(shot.n)")}
  sample=o.copyNextSampleBuffer();next=o.copyNextSampleBuffer()
 }else{
  picture=photo(url)
 }
 let overlay=label(shot)
 let closing=shot.end>shot.fade ? label(shot,closing:true):nil
 var reads=0
 for frame in first..<last {
  autoreleasepool {
   let t=Double(frame-first)/30, p=Double(frame-first)/Double(last-first)
   let base:CIImage
   if shot.v{
    let pos=shot.src+min(t,shot.fade-shot.start)*shot.speed
    guard sample != nil else {fatalError("No video frame at input time for \(shot.f)")}
    while let nxt=next, CMSampleBufferGetPresentationTimeStamp(nxt).seconds<=pos {
     sample=nxt;next=output!.copyNextSampleBuffer();reads+=1
    }
    base=CIImage(cvPixelBuffer:CMSampleBufferGetImageBuffer(sample!)!).transformed(by:transform)
   }else{base=picture!}
   let z=shot.v ? 1 : 1+0.032*(shot.n%2==0 ? p : 1-p)
   var im=fit(base,z,shot.x)
   if shot.fit {
    let scale=min(1080/base.extent.width,1920/base.extent.height)
    im=panel(base,scale,0.5,960).composited(over:backdrop(im)).cropped(to:bounds)
   }
   im=overlay.composited(over:im)
   if let out=closing,t>=shot.fade-shot.start {
    let fraction=(t-shot.fade+shot.start)/(shot.end-shot.fade)
    let light=1-ease(fraction/0.70)
    im=im.applyingFilter("CIColorMatrix",parameters:["inputRVector":CIVector(x:light,y:0,z:0,w:0),"inputGVector":CIVector(x:0,y:light,z:0,w:0),"inputBVector":CIVector(x:0,y:0,z:light,w:0)])
    let alpha=ease((fraction-0.36)/0.37)
    if alpha>0 {
     im=out.applyingFilter("CIColorMatrix",parameters:["inputAVector":CIVector(x:0,y:0,z:0,w:alpha)]).composited(over:im)
    }
   }
   while !input.isReadyForMoreMediaData{if writer.status == .failed { fatalError("\(String(describing:writer.error))") };Thread.sleep(forTimeInterval:0.003)}
   var pb:CVPixelBuffer?
   CVPixelBufferPoolCreatePixelBuffer(nil,pix.pixelBufferPool!,&pb)
   context.render(im,to:pb!,bounds:bounds,colorSpace:color)
   guard pix.append(pb!,withPresentationTime:CMTime(value:Int64(frame),timescale:30)) else{fatalError("append error")}
  }
 }
 reader?.cancelReading()
 print(shot.n,last-first,reads);fflush(stdout)
}
for shot in shots {try autoreleasepool{try render(shot,shot.end)}}
input.markAsFinished()
let done=DispatchSemaphore(value:0)
writer.finishWriting {done.signal()};done.wait()
if writer.status != .completed { fatalError("\(String(describing:writer.error))") }
