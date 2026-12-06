import Foundation
final class SetupRunner:CommandRunning,@unchecked Sendable {
    var calls:[[String]]=[];var created:URL?
    init(created:URL?=nil){self.created=created}
    func run(_ executable:URL,_ args:[String],log:URL?)throws->CommandResult{
        calls.append(args)
        if let created,args.contains("--create"){try FileManager.default.createDirectory(at:created.appendingPathComponent("drive_c"),withIntermediateDirectories:true);try Data("\"WineArch\" = \"win64\"".utf8).write(to:created.appendingPathComponent("cxbottle.conf"))}
        return .init(status:0,output:"")
    }
}
@main struct SetupTests {
    static func main() async throws{
        let fm=FileManager.default,root=URL(fileURLWithPath:"/private/tmp/manker-setup-tests-"+UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true);defer{try? fm.removeItem(at:root)}
        var checks=0
        func check(_ x:Bool,_ label:String){precondition(x,label);checks+=1}
        func put(_ u:URL,_ text:String="fixture")throws{try fm.createDirectory(at:u.deletingLastPathComponent(),withIntermediateDirectories:true);try Data(text.utf8).write(to:u)}
        let apps=root.appendingPathComponent("Applications"),home=root.appendingPathComponent("home")
        check(RuntimeEnvironment.installations(home:home,systemApps:apps).isEmpty,"Clean Mac detects no CrossOver")
        let missing=RuntimeEnvironment.resolve(home:home,systemApps:apps)
        check(!missing.wine.exists && missing.bottleName=="Manker","Clean Mac defaults to a new Manker bottle")
        let app=CrossOverInstall(app:apps.appendingPathComponent("CrossOver.app"))
        try put(app.wine);try put(app.bottleTool)
        check(RuntimeEnvironment.installations(home:home,systemApps:apps).first?.name=="CrossOver","Regular CrossOver is supported")
        let preview=CrossOverInstall(app:home.appendingPathComponent("Applications/CrossOver Preview.app"));try put(preview.wine);try put(preview.bottleTool)
        check(RuntimeEnvironment.installations(home:home,systemApps:apps).count==2,"Preview in user Applications is also supported")
        let legacy=RuntimeEnvironment.bottleRoot(home:home).appendingPathComponent("AnkerGames")
        try fm.createDirectory(at:legacy.appendingPathComponent("drive_c"),withIntermediateDirectories:true);try put(legacy.appendingPathComponent("cxbottle.conf"),"\"WineArch\" = \"win64\"")
        check(RuntimeEnvironment.resolve(home:home,systemApps:apps).bottle.path==legacy.path,"Existing legacy library is preserved")
        try put(legacy.appendingPathComponent("drive_c/Program Files/Steam/steam.exe"))
        let bottles=RuntimeEnvironment.bottles(home:home)
        check(bottles.count==1 && bottles[0].is64Bit && bottles[0].steam != nil,"Detect 64-bit bottle and Steam outside x86 default path")
        try RuntimeEnvironment.save(.init(crossoverPath:preview.app.path,bottleName:"My Games",setupCompleted:true),home:home)
        let selected=RuntimeEnvironment.resolve(home:home,systemApps:apps)
        check(selected.wine.path==preview.wine.path && selected.bottleName=="My Games","Saved runtime and bottle selection survive restart")
        check(RuntimeEnvironment.selection(home:home)?.setupCompleted==true,"Setup completion is saved")
        check(!RuntimeEnvironment.validBottleName("../escape") && !RuntimeEnvironment.validBottleName("bad\\name") && !RuntimeEnvironment.validBottleName("default") && RuntimeEnvironment.validBottleName("My Games"),"Bottle names are validated without banning spaces")
        let target=RuntimeEnvironment.bottleRoot(home:home).appendingPathComponent("Manker")
        let runner=SetupRunner(created:target)
        let created=try RuntimeEnvironment.createBottle("Manker",using:app,home:home,runner:runner)
        check(created.appendingPathComponent("drive_c/Games").exists,"New bottle gets Games directory")
        check(runner.calls[0].contains("win10_64") && runner.calls[0].contains("--install"),"Use CrossOver's 64-bit template and registration command")
        do{_ = try RuntimeEnvironment.createBottle("Manker",using:app,home:home,runner:runner);fatalError("Overwrote bottle")}catch{checks+=1}
        check(runner.calls.count==1,"Existing bottles cannot be overwritten by setup")
        let service=WineService(paths:selected,runner:runner);_ = try service.command(["--version"])
        check(runner.calls.last?.prefix(2)==["--bottle","My Games"],"Wine commands use the selected bottle instead of a hardcoded name")
        print("PASS: \(checks) environment setup checks")
        if CommandLine.arguments.contains("--live-download"){
            let file=try await RuntimeEnvironment.downloadSteam(to:root)
            check((try Data(contentsOf:file)).starts(with:[0x4d,0x5a]),"Download official Steam installer without executing it")
            print("PASS: official Steam installer download verified")
        }
        if CommandLine.arguments.contains("--live-create"){
            guard let installed=RuntimeEnvironment.installations().first else{fatalError("CrossOver unavailable")}
            let name="Manker Setup Verification "+String(UUID().uuidString.prefix(8))
            let bottle=try RuntimeEnvironment.createBottle(name,using:installed)
            check(RuntimeEnvironment.validBottle(bottle),"Real CrossOver creates and registers a fresh bottle")
            let tasklist=try WineService(paths:.init(bottle:bottle,wine:installed.wine,support:root)).processes()
            check(!tasklist.isEmpty,"Fresh bottle can run a Windows process query")
            let cleanup=try NativeRunner().run(installed.bottleTool,["--bottle",name,"--delete","--force"])
            check(cleanup.status==0 && !bottle.exists,"Remove only the disposable verification bottle")
            print("PASS: live bottle creation, initialization, process query and cleanup")
        }
    }
}
