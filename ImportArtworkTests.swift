import Foundation
@main struct ImportArtworkTests {
    static func main() async throws {
        var checks=0
        func check(_ x:Bool,_ label:String){precondition(x,label);checks+=1}
        let root=URL(fileURLWithPath:"/private/tmp/anker-integration-"+UUID().uuidString)
        let fm=FileManager.default;try fm.createDirectory(at:root,withIntermediateDirectories:true);defer{try? fm.removeItem(at:root)}
        let paths=AppPaths(bottle:root.appendingPathComponent("bottle"),wine:URL(fileURLWithPath:"/usr/bin/true"),support:root.appendingPathComponent("support"))
        try fm.createDirectory(at:paths.games,withIntermediateDirectories:true)
        let source=root.appendingPathComponent("download/Test Game")
        try fm.createDirectory(at:source,withIntermediateDirectories:true)
        try Data("game fixture".utf8).write(to:source.appendingPathComponent("Fixture.exe"))
        try Data("engine marker".utf8).write(to:source.appendingPathComponent("UnityPlayer.dll"))
        let zip=root.appendingPathComponent("game.zip")
        let packed=try NativeRunner().run(URL(fileURLWithPath:"/usr/bin/ditto"),["-c","-k","--keepParent",source.path,zip.path])
        check(packed.status==0,"Create valid ZIP fixture")
        check(GameImporter.archiveStamp(zip)==nil,"Fresh ZIP must wait until settled")
        try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-120)],ofItemAtPath:zip.path)
        check(GameImporter.archiveStamp(zip) != nil,"Settled ZIP can be imported")
        let imported=try GameImporter.importZIP(zip,paths:paths,existing:[])
        check(imported=="Added Fixture","Extract and import game from ZIP")
        let games=try LibraryScanner.scan(paths.games).games
        check(games.count==1 && games[0].primary.exe.exists,"Installed game is detected")
        check(zip.exists,"Original archive remains intact")
        let again=try GameImporter.importZIP(zip,paths:paths,existing:games)
        check(again.hasPrefix("Already in your library:"),"Repeated import reuses existing game")
        check(try fm.contentsOfDirectory(at:paths.games,includingPropertiesForKeys:nil).count==1,"Repeated ZIP cannot create duplicate folders")
        check(!GameImporter.safeMember("../escape.exe") && !GameImporter.safeMember("/tmp/escape.exe") && !GameImporter.safeMember("folder\\..\\escape.exe"),"Reject path traversal and absolute archive entries")
        check(GameImporter.safeMember("Hela of Mice And Magic/Hela.exe"),"Accept normal paths with spaces")
        let candidates=[(3161310,"Hela: of Mice & Magic"),(123,"Another game")]
        check(SteamArtwork.matchedID(candidates,name:"Hela of Mice And Magic")==3161310,"Match title punctuation and ampersands")
        check(SteamArtwork.matchedID(candidates,name:"Hela")==nil,"Do not assign loosely matching artwork")
        check(SteamArtwork.matchedID([(1,"Test"),(2,"Test")],name:"Test")==nil,"Ambiguous titles keep placeholder")
        check(!SteamArtwork.trustedImage(URL(string:"https://example.com/art.jpg")!),"Only trusted Steam image hosts")
        let old=try JSONDecoder().decode(LibraryData.self,from:Data("{\"version\":2,\"games\":{}}".utf8))
        check(!old.autoImport && old.watchFolder==nil && old.importedArchives.isEmpty,"Existing library upgrades without silently choosing a downloads folder")
        var saved=old;saved.watchFolder="/example/downloads";saved.autoImport=true;saved.importedArchives=["test":"stamp"];saved.failedArchives=["failed":"stamp"];saved.downloadSetupSeen=true
        let restored=try JSONDecoder().decode(LibraryData.self,from:JSONEncoder().encode(saved))
        check(restored.watchFolder==saved.watchFolder && restored.autoImport && restored.importedArchives==saved.importedArchives && restored.failedArchives==saved.failedArchives && restored.downloadSetupSeen,"Watch-folder settings and archive history survive restart")
        if CommandLine.arguments.contains("--live-artwork") {
            let live=try LibraryScanner.scan(AppPaths.live.games)
            guard let hela=live.games.first(where:{$0.title.lowercased()=="hela"}) else{fatalError("Hela not found")}
            let service=SteamArtwork.shared
            let meta=await service.metadata(for:hela)
            check(meta?.appID==3161310,"Live automatic lookup identifies correct Hela store ID")
            let cover=await service.file(for:hela,hero:false),hero=await service.file(for:hela,hero:true)
            check(cover?.exists==true && hero?.exists==true,"Live cover and hero artwork downloaded and cached")
            let cached=await service.file(for:hela,hero:false)
            check(cached==cover,"Subsequent lookup reuses cached cover")
            print("Hela artwork: \(meta?.title ?? "") · \(cover?.lastPathComponent ?? "") · \(hero?.lastPathComponent ?? "")")
        }
        print("PASS: \(checks) artwork and import checks")
    }
}
