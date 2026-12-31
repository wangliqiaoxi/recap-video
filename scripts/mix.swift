import AVFoundation
let args=CommandLine.arguments
let video=AVURLAsset(url:URL(fileURLWithPath:args[1]))
let music=AVURLAsset(url:URL(fileURLWithPath:args[3]))
let offset=Double(args[4])!,level=Float(args[5])!,tail=Double(args[6])!
let movie=AVMutableComposition()
let duration=video.duration
func time(_ sec:Double)->CMTime{CMTime(seconds:sec,preferredTimescale:60000)}
let master=movie.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid)!
try master.insertTimeRange(CMTimeRange(start:.zero,duration:duration),of:video.tracks(withMediaType:.video)[0],at:.zero)
let bed=movie.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)!
try bed.insertTimeRange(CMTimeRange(start:time(offset),duration:duration),of:music.tracks(withMediaType:.audio)[0],at:.zero)
let bg=AVMutableAudioMixInputParameters(track:bed)
let fade=min(max(0.35,tail),duration.seconds*0.75)
bg.setVolumeRamp(fromStartVolume:0,toEndVolume:level,timeRange:CMTimeRange(start:.zero,duration:time(min(0.18,duration.seconds*0.15))))
bg.setVolumeRamp(fromStartVolume:level,toEndVolume:0,timeRange:CMTimeRange(start:time(duration.seconds-fade),duration:time(fade*0.97)))
let mix=AVMutableAudioMix()
struct Cue:Decodable {let time:Double,source:Double}
struct Clip:Decodable {let f:String,start:Double,end:Double,cue:Cue?}
let clips=try JSONDecoder().decode([Clip].self,from:Data(contentsOf:URL(fileURLWithPath:args[7])))
var tracks:[AVAudioMixInputParameters]=[bg]
for clip in clips {
 guard let cue=clip.cue else{continue}
 let a=AVURLAsset(url:URL(fileURLWithPath:clip.f))
 guard let src=a.tracks(withMediaType:.audio).first else {fatalError("Missing cue audio")}
 let before=min(0.12,cue.time-clip.start,cue.source-src.timeRange.start.seconds)
 let after=min(0.40,clip.end-cue.time,src.timeRange.end.seconds-cue.source)
 guard before>=0 && after>0 else{fatalError("Cue outside audio track")}
 let at=time(cue.time-before)
 let fx=movie.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)!
 try fx.insertTimeRange(CMTimeRange(start:time(cue.source-before),duration:time(before+after)),of:src,at:at)
 let level=AVMutableAudioMixInputParameters(track:fx)
 if before>0 {level.setVolumeRamp(fromStartVolume:0,toEndVolume:0.62,timeRange:CMTimeRange(start:at,duration:time(before*0.8)))}
 level.setVolumeRamp(fromStartVolume:0.62,toEndVolume:0,timeRange:CMTimeRange(start:time(cue.time),duration:time(after)))
 tracks.append(level)
}
mix.inputParameters=tracks
let export=AVAssetExportSession(asset:movie,presetName:AVAssetExportPresetHighestQuality)!
export.audioMix=mix
export.outputURL=URL(fileURLWithPath:args[2])
export.outputFileType = .mp4
export.shouldOptimizeForNetworkUse=true
export.timeRange=CMTimeRange(start:.zero,duration:duration)
let wait=DispatchSemaphore(value:0)
export.exportAsynchronously{wait.signal()};wait.wait()
if export.status != .completed {fatalError("\(String(describing:export.error))")}
