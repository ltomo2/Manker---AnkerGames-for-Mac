import Foundation
import Darwin
import CoreGraphics

enum QualityPreset:String,Codable,CaseIterable,Sendable {
    case automatic="Auto", basic="Basic",low="Low",medium="Medium",high="High",ultra="Ultra",gameDefault="Game default"
    var resolution:String {switch self{case .basic:return "960 × 540";case .low:return "1280 × 720";case .medium,.automatic,.gameDefault:return "1600 × 900";case .high:return "1920 × 1080";case .ultra:return "2560 × 1440"}}
    var fps:Int {self == .basic ? 30:60}
    var unrealLevel:Int {switch self{case .basic,.low:return 0;case .medium:return 1;case .high:return 2;case .ultra:return 3;default:return 1}}
}
struct HardwareProfile:Sendable {
    var chip:String;var memoryGB:Int;var cores:Int;var screenWidth:Int=1512;var screenHeight:Int=982
    var recommended:QualityPreset {
        if memoryGB<8{return .basic}
        if memoryGB<16{return .low}
        if memoryGB>=24 && (chip.contains("Pro") || chip.contains("Max") || chip.contains("Ultra")){return .high}
        return .medium
    }
    static var current:HardwareProfile {
        var size=0;sysctlbyname("machdep.cpu.brand_string",nil,&size,nil,0)
        var chars=[CChar](repeating:0,count:max(1,size));chars.withUnsafeMutableBufferPointer{p in _=sysctlbyname("machdep.cpu.brand_string",p.baseAddress,&size,nil,0)}
        let name=String(cString:chars)
        let bounds=CGDisplayBounds(CGMainDisplayID());return .init(chip:name.isEmpty ? "This Mac":name,memoryGB:Int(ProcessInfo.processInfo.physicalMemory/1_073_741_824),cores:ProcessInfo.processInfo.processorCount,screenWidth:Int(bounds.width),screenHeight:Int(bounds.height))
    }
}
struct QualityPresets {
    static func effective(_ settings:GameSettings,hardware:HardwareProfile = .current)->QualityPreset {settings.quality == .automatic ? hardware.recommended:settings.quality}
    static func resolution(_ settings:GameSettings,hardware:HardwareProfile = .current)->String {
        guard settings.resolution=="Match preset" else{return settings.resolution}
        let requested=effective(settings,hardware:hardware).resolution
        guard settings.display == .windowed else{return requested}
        let presets=["960 × 540","1280 × 720","1440 × 900","1600 × 900","1920 × 1080","2560 × 1440"]
        let index=presets.firstIndex(of:requested) ?? 1
        return presets.prefix(index+1).reversed().first {r in let p=r.components(separatedBy:" × ");return (Int(p[0]) ?? 0)<=max(960,hardware.screenWidth-100) && (Int(p[1]) ?? 0)<=max(540,hardware.screenHeight-100)} ?? "960 × 540"
    }
    static func unityName(_ g:Game,_ s:GameSettings,hardware:HardwareProfile = .current)->String? {
        if !s.unityQualityName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty{return s.unityQualityName.trimmingCharacters(in:.whitespacesAndNewlines)}
        guard ["yapyap","ghostjanitors"].contains(g.id) else{return nil}
        switch effective(s,hardware:hardware){case .basic:return "Very Low";case .low:return "Low";case .medium:return "Medium";case .high:return "High";case .ultra:return "Ultra";default:return nil}
    }
    static func flags(_ g:Game,_ s:GameSettings,hardware:HardwareProfile = .current)->[String] {
        let q=effective(s,hardware:hardware);guard q != .gameDefault else{return []}
        switch g.engine {
        case .unity:if let name=unityName(g,s,hardware:hardware){return ["-screen-quality",name]};return []
        case .godot:return ["--max-fps",String(q.fps)]
        case .unreal:
            let level=q.unrealLevel
            var cmds=["ViewDistanceQuality","AntiAliasingQuality","ShadowQuality","PostProcessQuality","TextureQuality","EffectsQuality","FoliageQuality","ShadingQuality"].map{"sg."+$0+" "+String(level)}
            if q == .basic{cmds += ["sg.ResolutionQuality 70"]}else{cmds += ["sg.ResolutionQuality 100"]}
            cmds += ["t.MaxFPS "+String(q.fps)]
            return ["-ExecCmds="+cmds.joined(separator:",")]
        case .unknown:return []
        }
    }
    static func explanation(_ g:Game,_ s:GameSettings)->String {
        let q=effective(s);let res=resolution(s)
        if q == .gameDefault{return "Leaves visual detail at the game’s own settings. Display mode and custom window size still apply."}
        switch g.engine {
        case .unity:
            if let n=unityName(g,s){return "Requests the game’s \"\(n)\" quality level and \(res) resolution. The game may override these from its own saved settings."}
            return "Requests \(res) resolution. This game’s quality-level names have not been verified, so shadows and textures stay game-controlled."
        case .unreal:return "Requests \(res), \(q.fps) FPS and Unreal scalability level \(q.unrealLevel) for shadows, textures, effects and view distance. Game builds may override or ignore console settings."
        case .godot:return "Requests \(res) and a \(q.fps) FPS limit. Individual shadows and texture quality remain controlled by this Godot game."
        case .unknown:return "This game’s engine isn’t recognised. Use its own visual settings; presets are not applied."
        }
    }
}
