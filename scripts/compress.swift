import Foundation
import AVFoundation
import VideoToolbox
let args=CommandLine.arguments
let asset=AVURLAsset(url:URL(fileURLWithPath:args[1]))
let reader=try AVAssetReader(asset:asset)
let writer=try AVAssetWriter(outputURL:URL(fileURLWithPath:args[2]),fileType:.mp4)
writer.shouldOptimizeForNetworkUse=true
let video=asset.tracks(withMediaType:.video)[0]
let audio=asset.tracks(withMediaType:.audio).first
let vo=AVAssetReaderTrackOutput(track:video,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])

let compression:[String:Any]=[AVVideoAverageBitRateKey:Int(args[3])!,AVVideoExpectedSourceFrameRateKey:30,AVVideoMaxKeyFrameIntervalKey:60,AVVideoAllowFrameReorderingKey:true,AVVideoProfileLevelKey:kVTProfileLevel_HEVC_Main_AutoLevel]
let vi=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.hevc,AVVideoWidthKey:1080,AVVideoHeightKey:1920,AVVideoCompressionPropertiesKey:compression])
vi.transform=video.preferredTransform
var streams=[(vo,vi)]
if let a=audio {
 let ao=AVAssetReaderTrackOutput(track:a,outputSettings:nil)
 let ai=AVAssetWriterInput(mediaType:.audio,outputSettings:nil,sourceFormatHint:(a.formatDescriptions.first as! CMFormatDescription))
 streams.append((ao,ai))
}
for (output,input) in streams {output.alwaysCopiesSampleData=false;reader.add(output);writer.add(input)}
guard reader.startReading(),writer.startWriting() else{fatalError("\(String(describing:writer.error)) \(String(describing:reader.error))")}
writer.startSession(atSourceTime:.zero)
let group=DispatchGroup()
func copySamples(_ output:AVAssetReaderTrackOutput,_ input:AVAssetWriterInput){
 group.enter()
 let queue=DispatchQueue(label:input.mediaType.rawValue)
 var n=0
 input.requestMediaDataWhenReady(on:queue){
  while input.isReadyForMoreMediaData {
   let done=autoreleasepool { () -> Bool in
    guard let sample=output.copyNextSampleBuffer() else{return true}
    guard input.append(sample) else{fatalError("\(String(describing:writer.error))")}
    n+=1
    if input.mediaType == .video && n%900==0 {print(n);fflush(stdout)}
    return false
   }
   if done{input.markAsFinished();print(input.mediaType.rawValue,n);group.leave();return}
  }
 }
}
for (output,input) in streams {copySamples(output,input)}
group.wait()
guard reader.status == .completed else {fatalError("\(String(describing:reader.error))")}
writer.endSession(atSourceTime:asset.duration)
let wait=DispatchSemaphore(value:0)
writer.finishWriting{wait.signal()}
wait.wait()
guard writer.status == .completed else {fatalError("\(String(describing:writer.error))")}
print("done")
