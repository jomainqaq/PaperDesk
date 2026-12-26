import CoreGraphics
import Foundation

@main struct PlacementTest {
    static func main(){
        let short=SelectionLayout.fittedWidth("外部验证",fontSize:18)
        let long=SelectionLayout.fittedWidth(String(repeating:"多行译文随选区宽度变化。",count:50),fontSize:18)
        precondition(short==310 && long>short && long<=630)
        print("Measured translation widths",short,long)
        let panel=CGSize(width:830,height:740)
        func lines(x:Int,y:Int,width:Int,count:Int)->[CGRect]{
            (0..<count).map{CGRect(x:x,y:y+22*$0,width:width,height:19)}
        }
        func assertFit(_ rows:[CGRect],height:CGFloat,side:String){
            let layout=SelectionLayout(viewport:panel,lines:rows,preferredWidth:468,editing:false)
            let frame=CGRect(origin:layout.origin(height:height),size:CGSize(width:layout.width,height:height))
            let b=layout.bounds
            switch side {
            case "top":precondition(frame.maxY<=b.minY-10)
            case "bottom":precondition(frame.minY>=b.maxY+10)
            case "right":precondition(frame.minX>=b.maxX+10)
            case "left":precondition(frame.maxX<=b.minX-10)
            default:break
            }
            precondition(!rows.contains(where:{frame.intersects($0)}))
            print(side,frame)
        }
        assertFit(lines(x:30,y:20,width:620,count:7),height:340,side:"bottom")
        assertFit(lines(x:40,y:470,width:650,count:9),height:300,side:"top")
        assertFit(lines(x:38,y:130,width:385,count:17),height:360,side:"right")
        assertFit(lines(x:440,y:90,width:360,count:19),height:270,side:"left")
        let anchor=SelectionLayout(viewport:panel,lines:lines(x:65,y:325,width:560,count:6),preferredWidth:424,editing:false)
        precondition(anchor.origin(height:148).y>anchor.bounds.maxY)
        precondition(anchor.origin(height:295).y<anchor.bounds.minY)
        let dragged=CGPoint(x:80,y:60)
        precondition(anchor.origin(height:312,manual:dragged)==dragged)
        var tests=0
        for width in [405,550,680,745,1200] {
            for height in [450,580,780,1012] {
                for n in [1,4,10,18,27,38]{
                    for x in [5,width/2]{
                        for y in [0,65,240,height-40]{
                            let view=CGSize(width:width,height:height)
                            let pane=CGRect(origin:.zero,size:view)
                            let boxes=lines(x:x,y:y,width:width/2-20,count:n).map{$0.intersection(pane)}.filter{!$0.isEmpty}
                            for edit in [true,false]{
                                let l=SelectionLayout(viewport:view,lines:boxes,preferredWidth:n>5 ? 630:310,editing:edit)
                                for h in [148,215,edit ? l.textLimit+296:l.textLimit+144]{
                                    for manual in [nil,CGPoint(x:-510,y:-80),CGPoint(x:1000,y:999)]{
                                        let pos=l.origin(height:h,manual:manual)
                                        let frame=CGRect(origin:pos,size:CGSize(width:l.width,height:h))
                                        precondition(pane.insetBy(dx:9,dy:9).contains(frame),"overflow \(view), \(frame)")
                                        tests+=1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        print("PASS",tests,"layout cases including narrow panels, extreme drag positions and editing")
    }
}
