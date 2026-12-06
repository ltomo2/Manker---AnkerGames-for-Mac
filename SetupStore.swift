import AppKit
import SwiftUI

extension LibraryStore {
    var setupApp:CrossOverInstall?{setupApps.first{$0.id==setupAppPath}}
    var selectedSetupBottle:BottleInfo?{setupBottles.first{$0.name==setupBottleChoice}}
    var runtimeReady:Bool{paths.wine.exists && RuntimeEnvironment.is64BitBottle(paths.bottle)}
    func openConnection(){guard !busy else{return};downloadsOpen=false;infoOpen=false;rescanConnection();connectionOpen=true}
    func rescanConnection(){
        guard !setupBusy else{return}
        refreshMicrophonePermission()
        let first=setupAppPath.isEmpty
        let configured=paths.wine.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        setupApps=RuntimeEnvironment.installations(extra:[configured]+(setupAppPath.isEmpty ? []:[URL(fileURLWithPath:setupAppPath)]))
        if !setupApps.contains(where:{$0.id==setupAppPath}){setupAppPath=setupApps.first?.id ?? ""}
        setupBottles=RuntimeEnvironment.bottles()
        if first,setupBottles.contains(where:{$0.name==paths.bottleName}){setupBottleChoice=paths.bottleName}
        refreshSetupReadiness()
        if setupApps.isEmpty{setupStatus="Start by installing CrossOver from CodeWeavers."}
        else if setupStatus.isEmpty{setupStatus="CrossOver found. Choose a bottle for your games."}
    }
    func refreshSetupReadiness(){
        setupBottleReady=runtimeReady && setupApp?.wine==paths.wine && setupBottleChoice==paths.bottleName
        setupSteamInstalled=setupBottleReady && RuntimeEnvironment.steamEXE(in:paths.bottle) != nil
    }
    func locateCrossOver(){let p=NSOpenPanel();p.title="Choose CrossOver";p.message="Choose the CrossOver or CrossOver Preview app you installed from CodeWeavers.";p.canChooseDirectories=false;p.canChooseFiles=true;p.allowedContentTypes=[.application];p.directoryURL=URL(fileURLWithPath:"/Applications");guard p.runModal() == .OK,let u=p.url else{return};let app=CrossOverInstall(app:u);guard app.valid else{setupStatus="That app doesn’t contain a usable CrossOver installation.";return};if !setupApps.contains(app){setupApps.append(app)};setupAppPath=app.id;refreshSetupReadiness()}
    func connectSetupBottle(newName:String){
        guard !setupBusy,!busy,running.isEmpty,let app=setupApp else{return}
        let create=setupBottleChoice=="__new__",choice=setupBottleChoice
        if !create,selectedSetupBottle?.is64Bit != true{setupStatus="Choose a 64-bit bottle, or create a new one.";return}
        setupBusy=true;setupStatus=create ? "Creating a 64-bit Windows game bottle…":"Connecting your game bottle…"
        let support=paths.support
        Task{do{
            let bottle=try await Task.detached{
                if create{return try RuntimeEnvironment.createBottle(newName.trimmingCharacters(in:.whitespacesAndNewlines),using:app)}
                let u=RuntimeEnvironment.bottleRoot().appendingPathComponent(choice)
                guard RuntimeEnvironment.validBottle(u) else{throw HelperError.message("That bottle is no longer available. Check again.")}
                try FileManager.default.createDirectory(at:u.appendingPathComponent("drive_c/Games"),withIntermediateDirectories:true);return u
            }.value
            try RuntimeEnvironment.save(.init(crossoverPath:app.app.path,bottleName:bottle.lastPathComponent))
            paths=AppPaths(bottle:bottle,wine:app.wine,support:support);running=[];steamRunning=false;processesKnown=false;setupBottleChoice=bottle.lastPathComponent
            setupBusy=false;rescanConnection();setupStatus=setupSteamInstalled ? "Your bottle and Steam are ready.":"Your game bottle is ready. Install Steam next, or continue without it.";refresh()
        }catch{setupBusy=false;setupStatus=error.localizedDescription}}
    }
    func installSetupSteam(){
        guard setupBottleReady,!setupBusy,!busy else{return}
        if RuntimeEnvironment.steamEXE(in:paths.bottle) != nil{setupSteamInstalled=true;setupStatus="Steam is already installed. Open it to sign in.";return}
        setupBusy=true;setupStatus="Downloading Steam from Valve…";let service=WineService(paths:paths)
        Task{do{
            let existing=try await Task.detached{try service.processes()}.value
            if existing.contains(where:{$0.image=="steamsetup.exe"}){setupBusy=false;setupStatus="Steam’s installer is already open. Complete it, then click Check again.";return}
            let installer=try await RuntimeEnvironment.downloadSteam(to:paths.support)
            let r=try await Task.detached{try service.command(["--no-wait","--cx-app",service.paths.windows(installer),"--"])}.value
            guard r.status==0 else{throw HelperError.message("Steam’s installer couldn’t open. Launch CrossOver once to complete activation, then retry.")}
            setupStatus="Steam’s installer is open. Complete its steps, then click Check again. Steam sign-in stays private in Steam."
        }catch{setupStatus=error.localizedDescription};setupBusy=false;refreshSetupReadiness()}
    }
    func openSetupSteam(){guard setupBottleReady,!setupBusy else{return};let service=WineService(paths:paths);setupBusy=true
        Task{do{_ = try await Task.detached{try service.showSteam()}.value;setupStatus="Steam is open. Sign in there when prompted."}catch{setupStatus=error.localizedDescription};setupBusy=false}
    }
    func refreshMicrophonePermission(){microphonePermission = .current}
    func requestMicrophone(){
        guard !microphoneRequestPending else{return}
        if microphonePermission == .denied || microphonePermission == .restricted{openMicrophoneSettings();return}
        microphoneRequestPending=true
        MicrophonePermission.request{[weak self] _ in Task{@MainActor in self?.microphonePermission = .current;self?.microphoneRequestPending=false}}
    }
    func openMicrophoneSettings(){NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)}
    func dismissConnection(){guard !setupBusy else{return};data.microphoneSetupSeen=true;save();connectionOpen=false}
    func finishConnection(){
        guard setupBottleReady,!setupBusy,let app=setupApp else{return}
        do{try RuntimeEnvironment.save(.init(crossoverPath:app.app.path,bottleName:paths.bottleName,setupCompleted:true));data.microphoneSetupSeen=true;save();connectionOpen=false;refresh()}catch{setupStatus=error.localizedDescription}
    }
}
