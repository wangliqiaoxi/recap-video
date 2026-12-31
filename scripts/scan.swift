import Foundation
import AVFoundation
import ImageIO

struct Source:Decodable {let path:String,id:String,video:Bool}
let input=try JSONDecoder().decode([Source].self,from:FileHandle.standardInput.readDataToEndOfFile())
let root=URL(fileURLWithPath:CommandLine.arguments[1])
func save(_ image:CGImage,_ key:String)->Bool{
 let url=root.appendingPathComponent(key+".jpg")
 guard let target=CGImageDestinationCreateWithURL(url as CFURL,"public.jpeg" as CFString,1,nil) else{return false}
 CGImageDestinationAddImage(target,image,[kCGImageDestinationLossyCompressionQuality:0.80] as CFDictionary)
 return CGImageDestinationFinalize(target)
}
for s in input {
 autoreleasepool {
  let url=URL(fileURLWithPath:s.path)
  var row:[String:Any]=["id":s.id]
  var frames=[[String:Any]]()
  if s.video {
   let a=AVURLAsset(url:url)
   if let tr=a.tracks(withMediaType:.video).first,a.duration.seconds.isFinite,a.duration.seconds>0 {
    let d=a.duration.seconds
    let size=tr.naturalSize.applying(tr.preferredTransform)
    row["width"]=abs(size.width);row["height"]=abs(size.height)
    row["duration"]=d;row["fps"]=tr.nominalFrameRate
    for m in a.metadata {
     if m.commonKey == .commonKeyCreationDate {row["stamp"]=m.stringValue}
     if m.commonKey == .commonKeyLocation {row["gps"]=m.stringValue}
    }
    let g=AVAssetImageGenerator(asset:a)
    g.appliesPreferredTrackTransform=true
    g.maximumSize=CGSize(width:448,height:448)
    g.requestedTimeToleranceBefore=CMTime(seconds:0.12,preferredTimescale:600)
    g.requestedTimeToleranceAfter=g.requestedTimeToleranceBefore
    let count=d>60 ? 12:6
    for i in 0..<count {
     var actual=CMTime.zero
     let t=CMTime(seconds:d*(Double(i)+0.5)/Double(count),preferredTimescale:600)
     let key="\(s.id)_\(i)"
     if let img=try? g.copyCGImage(at:t,actualTime:&actual),save(img,key){
      frames.append(["key":key,"time":actual.seconds])
     }
    }
   }
  }else if let source=CGImageSourceCreateWithURL(url as CFURL,nil),
   let p=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any],
   let im=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:540,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary),save(im,s.id){
   let rot=(p["Orientation"] as? Int ?? 1)>4
   row["width"]=p[rot ? "PixelHeight":"PixelWidth"]; row["height"]=p[rot ? "PixelWidth":"PixelHeight"]
   row["stamp"]=(p["{Exif}"] as? [String:Any])?["DateTimeOriginal"]
   if let gps=p["{GPS}"] as? [String:Any],let lat=gps["Latitude"] as? Double,let lon=gps["Longitude"] as? Double{
    row["gps"]=[(gps["LatitudeRef"] as? String=="S" ? -lat:lat),(gps["LongitudeRef"] as? String=="W" ? -lon:lon)]
   }
   frames=[["key":s.id,"time":0]]
  }
  row["frames"]=frames
  print(String(data:try! JSONSerialization.data(withJSONObject:row),encoding:.utf8)!)
  fflush(stdout)
 }
}
