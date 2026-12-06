import AppKit
import SwiftUI
import Combine

@MainActor final class LibraryStore:ObservableObject {
    @Published var games:[Game]=[]
    @Published var startupChecking=true
    @Published var selectedID:String?
    @Published var search=""
    @Published var filter="Library"
    @Published var data=LibraryData()
    @Published var running:Set<String>=[]
    @Published var steamRunning=false
    @Published var processesKnown=false
    @Published var busy=false
    @Published var status="Ready for your next session"
    @Published var error:String?
    @Published var settingsOpen=false
    @Published var infoOpen=false
    @Published var filesOpen=false
    @Published var downloadsOpen=false
    @Published var connectionOpen=false
    @Published var microphonePermission=MicrophonePermission.current
    @Published var microphoneRequestPending=false
    @Published var setupApps:[CrossOverInstall]=[]
    @Published var setupBottles:[BottleInfo]=[]
    @Published var setupAppPath=""
    @Published var setupBottleChoice="__new__"
    @Published var setupStatus=""
    @Published var setupBusy=false
    @Published var setupSteamInstalled=false
    @Published var setupBottleReady=false
    @Published var downloadStatus="Choose a downloads folder to get started"
    var lastDownloadScan=Date.distantPast
    var importingZIP=false
    @Published var duplicateLocations=0
    @Published var hiddenLaunchers=0
    @Published var airbandRunning=false
    @Published var paths:AppPaths
    var timer:Timer?
    var checking=false
    var keepingSteam=false
    var lastKeepAliveAttempt=Date.distantPast
    var selected:Game?{games.first{$0.id==selectedID}}
    var visible:[Game] {
        var v=games.filter{!data.hidden.contains($0.id)}
        if filter=="Favorites"{v=v.filter{saved($0).favorite}}
        if filter=="Recently played"{v=v.filter{saved($0).lastPlayed != nil}.sorted{(saved($0).lastPlayed ?? .distantPast)>(saved($1).lastPlayed ?? .distantPast)}}
        if !search.isEmpty{v=v.filter{$0.title.localizedCaseInsensitiveContains(search)}}
        return v
    }
    init(paths:AppPaths = .live){self.paths=paths;do{try paths.prepareSupport()}catch{self.error="Couldn’t migrate your saved library: "+error.localizedDescription};load();lastDownloadScan=data.lastArchiveScan ?? .distantPast;connectionOpen = paths.support.path==RuntimeEnvironment.support.path && (!data.microphoneSetupSeen || !paths.wine.exists || !RuntimeEnvironment.is64BitBottle(paths.bottle) || (RuntimeEnvironment.steamEXE(in:paths.bottle)==nil && RuntimeEnvironment.selection()?.setupCompleted != true));downloadsOpen = !connectionOpen && !data.downloadSetupSeen;if connectionOpen{rescanConnection()};refresh();timer=Timer.scheduledTimer(withTimeInterval:5,repeats:true){[weak self] _ in Task{@MainActor in self?.checkProcesses();self?.scanDownloads()}}}
    var configURL:URL{paths.support.appendingPathComponent("library.json")}
    func load(){if let b=try? Data(contentsOf:configURL),let d=try? JSONDecoder().decode(LibraryData.self,from:b){data=d;selectedID=d.preferredSelection}}
    func save(){do{try FileManager.default.createDirectory(at:paths.support,withIntermediateDirectories:true);let e=JSONEncoder();e.outputFormatting=[.prettyPrinted,.sortedKeys];try e.encode(data).write(to:configURL,options:.atomic)}catch{self.error="Your settings could not be saved: "+error.localizedDescription}}
    func saved(_ g:Game)->SavedGame{data.games[g.id] ?? .init(settings:Profiles.settings(g))}
    func settings(_ g:Game)->GameSettings{saved(g).settings}
    func update(_ g:Game,_ edit:(inout GameSettings)->Void){var a=saved(g);edit(&a.settings);data.games[g.id]=a;save()}
    func settingBinding<T>(_ g:Game,_ key:WritableKeyPath<GameSettings,T>)->Binding<T>{Binding(get:{self.settings(g)[keyPath:key]},set:{v in self.update(g){$0[keyPath:key]=v}})}
    func select(_ g:Game){selectedID=g.id;data.preferredSelection=g.id;save()}
    func favorite(_ g:Game){var s=saved(g);s.favorite.toggle();data.games[g.id]=s;save()}
    func reset(_ g:Game){var v=saved(g);v.settings=Profiles.settings(g);data.games[g.id]=v;save();status="Recommended settings restored for "+g.title}
    func location(_ g:Game)->Location {
        if let p=saved(g).selectedLocation,let l=g.locations.first(where:{$0.exe.path==p}){return l};return g.primary
    }
    func setLocation(_ g:Game,_ path:String){var s=saved(g);s.selectedLocation=path;data.games[g.id]=s;save()}
    func migrate(_ g:Game){
        guard data.games[g.id]==nil else{return}
        let old=UserDefaults.standard;let name=g.primary.exe.lastPathComponent.lowercased();var v=SavedGame(settings:Profiles.settings(g))
        let options:[Graphics]=[.d3dmetal,.dxmt,.dxvk,.wine]
        if let n=old.object(forKey:"backend:"+name+":windowed") as? Int,options.indices.contains(n){v.settings.graphics=options[n]}
        if let n=old.object(forKey:"backend:"+name+":fullscreen") as? Int,options.indices.contains(n){v.settings.fullscreenGraphics=options[n]}
        else if g.id != "ghostjanitors",let n=old.object(forKey:"backend:"+name) as? Int,options.indices.contains(n){v.settings.graphics=options[n];v.settings.fullscreenGraphics=options[n]}
        if g.engine == .unity,let enabled=old.object(forKey:"direct:"+name) as? Bool{v.settings.singleThread=enabled}
        data.games[g.id]=v
    }
    func refresh(){guard !busy else{return};busy=true;status="Refreshing your library"
        let path=paths.games
        Task{do{let result=try await Task.detached{try LibraryScanner.scan(path)}.value;games=result.games;duplicateLocations=result.duplicateLocations;hiddenLaunchers=result.hiddenFileCount;for g in games{migrate(g)};if selected==nil{selectedID=games.first?.id};save();status=games.isEmpty ? "Add your first game to begin":"Library up to date · \(games.count) games"}catch{self.error=error.localizedDescription;status="Couldn’t refresh the library"};busy=false;startupChecking=false;checkProcesses()}
    }
    func checkProcesses(){guard !checking,!busy,!setupBusy,!connectionOpen,paths.wine.exists,RuntimeEnvironment.validBottle(paths.bottle) else{return};checking=true
        let service=WineService(paths:paths);let all=games
        Task{do{let (list,air)=try await Task.detached{let l=try service.processes();let apps=NSWorkspace.shared.runningApplications;return(l,apps.contains{$0.bundleIdentifier=="codes.kaeden.airband"})}.value;guard paths.bottle.path==service.paths.bottle.path,paths.wine.path==service.paths.wine.path else{checking=false;return};processesKnown=true;let steam=list.contains{$0.image=="steam.exe"};let active=Set(all.filter{g in list.contains{g.fileNames.contains($0.image)}}.map(\.id));if steamRunning != steam{steamRunning=steam};if running != active{running=active};if airbandRunning != air{airbandRunning=air}}catch{processesKnown=false};checking=false;keepSteamIfNeeded()}
    }
    func operate(_ message:String,_ body:@escaping @Sendable ()throws->String,then:((String)->Void)?=nil){guard !busy else{return};busy=true;status=message
        Task{do{let text=try await Task.detached{try body()}.value;status=text;then?(text)}catch{status="Couldn’t complete that action";self.error=error.localizedDescription};busy=false;checkProcesses()}
    }
    func play(_ g:Game){
        guard !busy else{return}
        guard runtimeReady else{openConnection();return}
        if running.contains(g.id){status=g.title+" is already running. Use ⌘Tab to switch to it.";return}
        let launcher=GameLauncher(wine:.init(paths:paths)),config=settings(g),loc=location(g),silent=data.silentSteam
        operate("Preparing "+g.title,{try launcher.launch(g,config,location:loc,silentSteam:silent){_ in}},then:{_ in var v=self.saved(g);v.lastPlayed=Date();v.launches += 1;self.data.games[g.id]=v;self.running.insert(g.id);self.save()})
    }
    func stop(_ g:Game,force:Bool){
        guard !busy else{return}
        if force{let a=NSAlert();a.messageText="Force quit \(g.title)?";a.informativeText="Unsaved game progress may be lost. Steam and your other games will stay open.";a.addButton(withTitle:"Force Quit");a.addButton(withTitle:"Cancel");guard a.runModal() == .alertFirstButtonReturn else{return}}
        let launcher=GameLauncher(wine:.init(paths:paths));operate(force ? "Stopping "+g.title:"Closing "+g.title){try launcher.stop(g,force:force)}
    }
    func setKeepSteam(_ enabled:Bool){data.keepSteamReady=enabled;save();if enabled{lastKeepAliveAttempt = .distantPast;keepSteamIfNeeded()}else{status="Steam background checks paused; its current session stays open."}}
    func keepSteamIfNeeded(){guard !connectionOpen,!setupBusy,data.keepSteamReady,processesKnown,!steamRunning,!busy,!keepingSteam,Date().timeIntervalSince(lastKeepAliveAttempt)>30 else{return};keepingSteam=true;lastKeepAliveAttempt=Date();let service=WineService(paths:paths),silent=data.silentSteam
        Task{do{let started=try await Task.detached{let lock=try LaunchLock(service.paths.bottle.appendingPathComponent(".helper-launch.lock"));defer{withExtendedLifetime(lock){}};return try service.ensureSteam({_ in},silently:silent)}.value;if started{status="Steam is ready in the background"};steamRunning=true}catch{status="Steam needs attention. Use Open Steam to check it."};keepingSteam=false}
    }
    func openSteam(){guard runtimeReady,RuntimeEnvironment.steamEXE(in:paths.bottle) != nil else{openConnection();return};let service=WineService(paths:paths);operate("Opening Steam’s window"){let lock=try LaunchLock(service.paths.bottle.appendingPathComponent(".helper-launch.lock"));defer{withExtendedLifetime(lock){}};return try service.showSteam()}}

    func reveal(_ g:Game){NSWorkspace.shared.activateFileViewerSelecting([location(g).exe])}
    func openLog(_ g:Game){let p=paths.support.appendingPathComponent("Logs/"+g.id+"-launch.log");if p.exists{NSWorkspace.shared.open(p)}else{status="No launch log yet. A log is saved when you launch this game."}}
    func chooseFolder(){guard !busy else{return};guard runtimeReady else{openConnection();return};let panel=NSOpenPanel();panel.title="Add a downloaded game";panel.message="Choose the whole extracted game folder. Existing games are detected before anything is copied.";panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.prompt="Add game";guard panel.runModal() == .OK,let source=panel.url else{return};importFolder(source)}
    func imported(_ text:String){
        if text.hasPrefix("Already in your library: "){let id=String(text.dropFirst("Already in your library: ".count));if let game=games.first(where:{$0.id==id}){select(game)};filter="Library";search="";status="Already installed — opened its existing library entry."}
        else{refresh()}
    }
    func importFolder(_ source:URL){guard !busy else{return};guard runtimeReady else{openConnection();return};let paths=paths,existing=games
        operate("Checking the game folder",{try GameImporter.add(source,paths:paths,existing:existing)},then:{text in Task{@MainActor in self.imported(text)}})
    }
    func chooseDownloadsFolder(){
        let panel=NSOpenPanel();panel.title="Choose your game downloads folder";panel.message="The helper will watch top-level ZIP files here, leave originals in place, and import completed games into your Manker library.";panel.canChooseFiles=false;panel.canChooseDirectories=true;panel.prompt="Watch this folder"
        if let path=data.watchFolder{panel.directoryURL=URL(fileURLWithPath:path)}else{panel.directoryURL=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/AnkerGames")}
        guard panel.runModal() == .OK,let folder=panel.url else{return}
        let u=folder.standardizedFileURL.resolvingSymlinksInPath(),bottle=paths.bottle.standardizedFileURL.resolvingSymlinksInPath()
        guard !u.path.hasPrefix(bottle.path+"/"),u.path != bottle.path else{error="Choose your Mac downloads folder, outside the CrossOver bottle.";return}
        data.watchFolder=u.path;data.autoImport=true;data.downloadSetupSeen=true;save();downloadStatus="Watching for completed ZIP downloads";lastDownloadScan = .distantPast;scanDownloads()
    }
    func finishDownloadsSetup(){data.downloadSetupSeen=true;save();downloadsOpen=false}
    func setAutoImport(_ enabled:Bool){data.autoImport=enabled;save();if enabled{lastDownloadScan = .distantPast;scanDownloads()}else{downloadStatus="Automatic imports paused"}}
    func scanDownloads(force:Bool=false){
        guard !connectionOpen,!setupBusy,paths.wine.exists,RuntimeEnvironment.validBottle(paths.bottle),(force || data.autoImport),let folder=data.watchFolder,!busy,!importingZIP,force || Date().timeIntervalSince(lastDownloadScan)>=43_200 else{return}
        lastDownloadScan=Date();data.lastArchiveScan=lastDownloadScan;save()
        let root=URL(fileURLWithPath:folder)
        guard let files=try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.contentModificationDateKey],options:[.skipsHiddenFiles]) else{downloadStatus="Downloads folder unavailable. Reconnect the drive or choose another folder.";return}
        let candidates=files.sorted{$0.lastPathComponent<$1.lastPathComponent}.compactMap{u->(URL,String)? in guard u.pathExtension.lowercased()=="zip",let stamp=GameImporter.archiveStamp(u),data.importedArchives[u.path] != stamp,data.failedArchives[u.path] != stamp else{return nil};return (u,stamp)}
        guard !candidates.isEmpty else{downloadStatus=data.failedArchives.isEmpty ? "Up to date · automatic scans every 12 hours":"Some ZIPs need attention. Use Retry failed ZIPs after checking them.";return}
        importingZIP=true;busy=true
        let paths=paths
        Task{var added=0,skipped=0,failed=0
            for (archive,stamp) in candidates{
                if !data.autoImport && !force{break}
                downloadStatus="Extracting "+archive.lastPathComponent;status=downloadStatus
                let existing=games
                do{
                    let result=try await Task.detached{try GameImporter.importZIP(archive,paths:paths,existing:existing)}.value
                    data.importedArchives[archive.path]=stamp;data.failedArchives[archive.path]=nil
                    if result.hasPrefix("Already"){skipped += 1}else{added += 1}
                    let resultScan=try await Task.detached{try LibraryScanner.scan(paths.games)}.value
                    games=resultScan.games;duplicateLocations=resultScan.duplicateLocations;hiddenLaunchers=resultScan.hiddenFileCount;for g in games{migrate(g)}
                }catch{data.failedArchives[archive.path]=stamp;failed += 1;downloadStatus=archive.lastPathComponent+": "+error.localizedDescription}
                save()
            }
            if failed==0{downloadStatus="Scan complete · \(added) added · \(skipped) already installed"}else{downloadStatus="\(failed) ZIP(s) need attention. Last issue: "+downloadStatus}
            status=downloadStatus;busy=false;importingZIP=false;checkProcesses()
        }
    }
    func retryDownloads(){data.failedArchives=[:];save();scanDownloads(force:true)}
    func installer(){guard !busy else{return};guard paths.wine.exists,RuntimeEnvironment.validBottle(paths.bottle) else{openConnection();return};let p=NSOpenPanel();p.title="Run Windows installer in Manker";p.message="Choose a setup EXE or MSI. Install into C:\\Games so the game appears in this library.";p.allowedContentTypes=[.init(filenameExtension:"exe")!, .init(filenameExtension:"msi")!];guard p.runModal() == .OK,let u=p.url else{return};let service=WineService(paths:paths)
        operate("Opening Windows installer") {let r=try service.command(u.pathExtension.lowercased()=="msi" ? ["--no-wait","--cx-app","msiexec.exe","--","/i",service.paths.windows(u)]:["--no-wait","--cx-app",service.paths.windows(u)]);guard r.status==0 else{throw HelperError.message("The installer could not start. Check that it is a Windows installer.")};return "Installer opened. When it finishes, click Refresh library."}
    }
}
