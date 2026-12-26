import AppKit
import CoreText
import Foundation
let out=URL(fileURLWithPath:"dist/PaperDesk.app/Contents/Resources/Samples",isDirectory:true)
for index in 0...1{
    let title=["Speech Screening","Multisite Study"][index]
    var bounds=CGRect(x:0,y:0,width:590,height:805)
    let url=out.appendingPathComponent(title+".pdf")
    let context=CGContext(url as CFURL,mediaBox:&bounds,[kCGPDFContextTitle:title] as CFDictionary)!
    let teal=CGColor(red:0.04,green:0.36,blue:0.32,alpha:1),ink=CGColor(gray:0.14,alpha:1)
    func text(_ s:String,_ y:CGFloat,_ font:String,_ size:CGFloat,_ color:CGColor,margin:CGFloat=48,spacing:CGFloat=4) -> CGFloat{
        let ps=NSMutableParagraphStyle();ps.lineSpacing=spacing
        let a=NSAttributedString(string:s,attributes:[.font:NSFont(name:font,size:size)!, .foregroundColor:NSColor(cgColor:color)!, .paragraphStyle:ps])
        let framesetter=CTFramesetterCreateWithAttributedString(a)
        let rect=CGRect(x:margin,y:0,width:590-2*margin,height:805-y)
        let path=CGPath(rect:rect,transform:nil)
        CTFrameDraw(CTFramesetterCreateFrame(framesetter,CFRange(),path,nil),context)
        let size=CTFramesetterSuggestFrameSizeWithConstraints(framesetter,CFRange(),nil,rect.size,nil)
        return y+size.height
    }
    func rule(_ y:CGFloat){
        context.setFillColor(teal);context.fill(CGRect(x:48,y:805-y,width:494,height:1))
    }
    for page in 1...2{
        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray:1,alpha:1));context.fill(bounds)
        _=text("PAPERDESK    /    SAMPLE ARTICLE     0\(index+1)                                           \(page)   /   2",35,"HelveticaNeue-Medium",11,teal)
        rule(59)
        let headline=index==0 ? "Evaluating speech screening at a new hospital":"Comparing screening across four hospitals"
        var y=text(page==1 ? headline:"Validation protocol",82,"Georgia-Bold",27,ink)+18
        y=text("Illustrative study   ·   Fictional data   ·   For reading practice only",y,"HelveticaNeue",12,teal)+26
        let parts:[[String]]
        if page==1 {
            parts=[
                ["Abstract",index==0 ? "To study generalization across clinical settings, we developed a speech screening model at three hospitals. A fourth hospital was reserved for external validation. The choice of decision threshold was made before testing at the held-out site.":"We evaluated a speech screening procedure in four hospitals using leave-one-site-out cross-validation. Each hospital served as the test site once. The decision threshold was selected separately within each training set."],
                ["1   Study design","The study included four independent hospitals. Each participant contributed one speech recording and one questionnaire. No participant appeared in more than one hospital."],
                ["2   External validation",index==0 ? "We selected the decision threshold using only the development data. We then applied this fixed threshold to all participants at the held-out site.":"We trained a separate model for each of four rounds. In each round, three hospitals contributed training data. We evaluated that model on the remaining hospital."],
                ["3   Statistical analysis","We estimated confidence intervals from 1,000 bootstrap samples, resampling participants within each hospital. See the validation protocol on page 2."]]
        }else{
            parts=[
                ["4   Threshold selection",index==0 ? "We trained one model with data from hospitals A, B and C. The decision threshold was fixed at 0.42. Hospital D supplied only the test data. We did not adjust this threshold after seeing the test results.":"The four training rounds produced thresholds of 0.35, 0.40, 0.44 and 0.39. Hospitals A, B, C and D were the respective test sites. Thresholds were frozen before evaluating each test set."],
                ["5   Interpretation",index==0 ? "Testing at one additional hospital assesses performance at a particular independent site. We did not estimate how results varied across all possible selections of the external hospital.":"The reported performance is the unweighted average over four test sites. Each hospital contributes equally, irrespective of its number of participants."],
                ["6   Limitations","These examples illustrate differences in validation design. They contain no clinical observations and cannot establish diagnostic validity."]]
        }
        for part in parts{
            y=text(part[0],y,"Georgia-Bold",17,ink)+6
            y=text(part[1],y,"Georgia",15,ink,spacing:4)+20
        }
        rule(752);_=text("FICTIONAL EXAMPLE      /      "+title.uppercased(),764,"HelveticaNeue",10,teal)
        context.endPDFPage()
    }
    context.closePDF()
}
let folder=URL(fileURLWithPath:"Build/PaperDesk.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
func makeIcon(_ pixels:Int)->Data{
    let c=CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x:CGFloat(pixels)/1024,y:CGFloat(pixels)/1024)
    func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat){
        c.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
    }
    let dark=CGColor(red:0.025,green:0.24,blue:0.26,alpha:1)
    c.saveGState();c.setShadow(offset:CGSize(width:0,height:-15),blur:22,color:CGColor(gray:0,alpha:0.24));c.setFillColor(dark);rect(88,88,848,848,203);c.fillPath();c.restoreGState()
    c.saveGState();rect(88,88,848,848,203);c.clip()
    let cols=[CGColor(red:0.13,green:0.64,blue:0.55,alpha:1),dark] as CFArray
    c.drawLinearGradient(CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:cols,locations:nil)!,start:CGPoint(x:180,y:950),end:CGPoint(x:850,y:75),options:[]);c.restoreGState()
    c.saveGState();c.setShadow(offset:CGSize(width:0,height:-13),blur:18,color:CGColor(gray:0,alpha:0.25))
    c.setFillColor(CGColor(gray:1,alpha:1));rect(235,224,426,576,50);c.fillPath();c.restoreGState()
    c.setFillColor(dark)
    for (i,l) in [249,206,230,140].enumerated(){rect(311,CGFloat(675-i*82),CGFloat(l),25,12);c.fillPath()}
    c.setFillColor(CGColor(red:0.85,green:0.99,blue:0.71,alpha:1));rect(476,260,329,278,75);c.fillPath()
    c.move(to:CGPoint(x:537,y:290));c.addLine(to:CGPoint(x:537,y:190));c.addLine(to:CGPoint(x:655,y:283));c.fillPath()
    c.setStrokeColor(dark);c.setLineWidth(24);c.setLineCap(.round);c.setLineJoin(.round)
    c.move(to:CGPoint(x:558,y:449));c.addLine(to:CGPoint(x:610,y:398));c.addLine(to:CGPoint(x:558,y:347));c.strokePath()
    c.move(to:CGPoint(x:650,y:350));c.addLine(to:CGPoint(x:719,y:350));c.strokePath()
    return NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    for scale in 1...2{
        try makeIcon(size*scale).write(to:folder.appendingPathComponent("icon_\(size)x\(size)"+(scale==1 ? "":"@2x")+".png"))
    }
}
try makeIcon(96).write(to:URL(fileURLWithPath:"Build/icon.png"))

func uint32(_ number:Int)->Data{var value=UInt32(number).bigEndian;return withUnsafeBytes(of:&value){Data($0)}}
var chunks=Data()
for (type,name) in [("icp4","16x16"),("icp5","32x32"),("icp6","32x32@2x"),("ic07","128x128"),("ic08","256x256"),("ic09","512x512"),("ic10","512x512@2x"),("ic11","16x16@2x"),("ic12","32x32@2x"),("ic13","128x128@2x"),("ic14","256x256@2x")] {
    let png=try Data(contentsOf:folder.appendingPathComponent("icon_"+name+".png"))
    chunks+=Data(type.utf8)+uint32(8+png.count)+png
}
let icon=Data("icns".utf8)+uint32(chunks.count+8)+chunks
try icon.write(to:out.deletingLastPathComponent().appendingPathComponent("PaperDesk.icns"))
