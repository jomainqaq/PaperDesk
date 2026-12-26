import CoreGraphics
import AppKit

/// All positions are relative to the visible PDF panel, not the full paper or window.
struct SelectionLayout {
    let viewport:CGSize
    let lines:[CGRect]
    let bounds:CGRect
    let width:CGFloat
    let textLimit:CGFloat
    private let edge:CGFloat=14
    private let gap:CGFloat=16

    // Measure the translated glyphs once per result, never on every scroll event.
    static func fittedWidth(_ translation:String, fontSize:CGFloat)->CGFloat {
        let paragraph=NSMutableParagraphStyle()
        paragraph.lineSpacing=4
        let attributes:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:fontSize),.paragraphStyle:paragraph]
        let str=translation as NSString
        for candidate in stride(from:CGFloat(310),through:630,by:20){
            let column=candidate-36
            let measure=str.boundingRect(with:CGSize(width:column,height:.greatestFiniteMagnitude),
                                         options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attributes)
            if measure.height<=column*0.75 {return candidate}
        }
        return 630
    }
    init(viewport:CGSize,lines:[CGRect],preferredWidth:CGFloat,editing:Bool,manual:Bool=false){
        self.viewport=viewport
        self.lines=lines
        let area=lines.reduce(CGRect.null){$0.union($1)}
        let b=area.isNull ? CGRect(x:viewport.width/2,y:viewport.height/2,width:0,height:0) : area
        bounds=b
        let available=max(1,viewport.width-2*edge)
        let side=floor(max(b.minX,viewport.width-b.maxX)-edge-gap)
        let vertical=max(b.minY,viewport.height-b.maxY)-edge-gap
        // Fit the other column when possible. Keep width independent of measured height
        // so line wrapping can't cause a layout feedback loop.
        let nearEdge=min(b.midX,viewport.width-b.midX)<preferredWidth/2
        let useSide = !manual && side>=310 && (nearEdge || b.height>viewport.height*0.24 || vertical<260)
        width=min(preferredWidth,available,useSide ? side : available)
        let controls:CGFloat=editing ? 296 : 144
        var limit=min(570,viewport.height*0.68,viewport.height-2*edge-controls)
        if !manual && side<width && vertical-controls>=55 {limit=min(limit,vertical-controls)}
        textLimit=max(55,floor(limit))
    }
    func clamp(_ origin:CGPoint,height:CGFloat)->CGPoint{
        CGPoint(x:max(edge,min(origin.x,viewport.width-edge-width)),
                y:max(edge,min(origin.y,viewport.height-edge-height)))
    }
    func origin(height:CGFloat,manual:CGPoint?=nil)->CGPoint{
        if let manual{return clamp(manual,height:height)}
        let b=bounds
        let x=b.midX-width/2,y=b.midY-height/2
        let below=CGPoint(x:x,y:b.maxY+gap), above=CGPoint(x:x,y:b.minY-gap-height)
        let right=CGPoint(x:b.maxX+gap,y:y),left=CGPoint(x:b.minX-width-gap,y:y)
        if x<0 && right.x+width<=viewport.width-edge {return clamp(right,height:height)}
        if x+width>viewport.width && left.x>=edge {return clamp(left,height:height)}
        if below.y+height<=viewport.height-edge {return clamp(below,height:height)}
        if above.y>=edge {return clamp(above,height:height)}
        if right.x+width<=viewport.width-edge {return clamp(right,height:height)}
        if left.x>=edge {return clamp(left,height:height)}

        // A full-height selection may leave no completely free side. Prefer covering
        // white space between selected lines over covering the lines themselves.
        let r=viewport.width-edge-width,d=viewport.height-edge-height
        var best=CGPoint.zero,score=CGFloat.infinity
        let candidates=[below,above,right,left,CGPoint(x:edge,y:d),CGPoint(x:r,y:d),
                        CGPoint(x:edge,y:edge),CGPoint(x:r,y:edge)]
        for point in candidates {
            let origin=clamp(point,height:height)
            let frame=CGRect(origin:origin,size:CGSize(width:width,height:height)).insetBy(dx:-3,dy:-3)
            let overlap=lines.reduce(CGFloat.zero){total,line in
                let part=frame.intersection(line)
                return total+(part.isNull ? 0:part.width*part.height)
            }
            if overlap<score {best=origin;score=overlap}
        }
        return best
    }
}
