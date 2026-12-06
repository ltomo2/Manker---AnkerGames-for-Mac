import Foundation
@main struct WatchFolderTests {
    @MainActor static func main() async throws {
        var checks=0
        func check(_ x:Bool,_ label:String){precondition(x,label);checks+=1}
        let fm=FileManager.default,root=URL(fileURLWithPath:"/private/tmp/anker-watch-"+UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true);defer{try? fm.removeItem(at:root)}
        let paths=AppPaths(bottle:root.appendingPathComponent("bottle"),wine:URL(fileURLWithPath:"/usr/bin/true"),support:root.appendingPathComponent("support"))
        try fm.createDirectory(at:paths.games,withIntermediateDirectories:true);try Data("\"WineArch\" = \"win64\"".utf8).write(to:paths.bottle.appendingPathComponent("cxbottle.conf"))
        let downloads=root.appendingPathComponent("downloads");try fm.createDirectory(at:downloads,withIntermediateDirectories:true)
        for n in 1...2 {
            let source=root.appendingPathComponent("Game \(n)");try fm.createDirectory(at:source,withIntermediateDirectories:true)
            try Data("unique game \(n)".utf8).write(to:source.appendingPathComponent("Game\(n).exe"));try Data("unity marker".utf8).write(to:source.appendingPathComponent("UnityPlayer.dll"))
            let archive=downloads.appendingPathComponent("Game \(n).zip")
            _=try NativeRunner().run(URL(fileURLWithPath:"/usr/bin/ditto"),["-c","-k","--keepParent",source.path,archive.path]);try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-120)],ofItemAtPath:archive.path)
        }
        let store=LibraryStore(paths:paths)
        for _ in 0..<100{if !store.busy{break};try await Task.sleep(for:.milliseconds(30))}
        store.data.watchFolder=downloads.path;store.data.autoImport=true;store.lastDownloadScan=Date();store.data.lastArchiveScan=store.lastDownloadScan;store.save()
        store.scanDownloads()
        check(!store.importingZIP && store.games.isEmpty,"12-hour interval prevents an early automatic rescan")
        store.data.autoImport=false;store.scanDownloads(force:true)
        for _ in 0..<200{if !store.busy{break};try await Task.sleep(for:.milliseconds(30))}
        check(store.games.count==2,"One manual scan imports all completed archives even while automation is paused")
        check(store.data.importedArchives.count==2,"Successful archive stamps persist")
        check(try fm.contentsOfDirectory(at:downloads,includingPropertiesForKeys:nil).count==2,"Original ZIPs retained")
        store.scanDownloads(force:true)
        check(!store.importingZIP && store.games.count==2,"Processed archives skipped without extracting again")
        let restored=LibraryStore(paths:paths)
        check(restored.data.watchFolder==downloads.path && restored.data.importedArchives.count==2,"Folder and import history restored")
        check(Date().timeIntervalSince(restored.lastDownloadScan)<60,"Scan interval survives helper restart")
        store.timer?.invalidate();restored.timer?.invalidate()
        print("PASS: \(checks) watched-folder workflow checks")
    }
}
