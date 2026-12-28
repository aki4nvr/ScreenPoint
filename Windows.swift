import Cocoa

struct Target {
    let id: Int, pid: Int, name: String, rect: CGRect
    var width: Int { Int(rect.width.rounded()) }
    var height: Int { Int(rect.height.rounded()) }
    static func visible() -> [Target] {
        guard let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] else {return []}
        return infos.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? Int, pid != Int(getpid()),
                  let id = info[kCGWindowNumber as String] as? Int,
                  let name = info[kCGWindowOwnerName as String] as? String,
                  let bounds = info[kCGWindowBounds as String] as? [String:CGFloat],
                  let x=bounds["X"], let y=bounds["Y"], let w=bounds["Width"], let h=bounds["Height"],
                  info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01, w > 5, h > 5 else { return nil }
            return Target(id:id,pid:pid,name:name,rect:CGRect(x:x,y:y,width:w,height:h))
        }
    }
}
