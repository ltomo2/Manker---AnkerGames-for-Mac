import Foundation

struct GameImporter {
    static func add(_ source:URL,paths:AppPaths,existing:[Game],name:String?=nil)throws->String {
        let fm=FileManager.default,u=source.standardizedFileURL.resolvingSymlinksInPath()
        guard !paths.games.path.hasPrefix(u.path+"/"),u.path != paths.games.path else{throw HelperError.message("Choose one extracted game folder, rather than the entire Games folder.")}
        let result=try LibraryScanner.scan(u.deletingLastPathComponent(),rootsOnly:[u])
        guard result.games.count==1 else{throw HelperError.message(result.games.isEmpty ? "No game launcher found. This archive may contain another archive or an installer. Extract or install it manually.":"Several games were found. Add each game folder separately.")}
        let candidate=result.games[0]
        if existing.contains(where:{$0.id==candidate.id}){return "Already in your library: "+candidate.id}
        let hashes=try candidate.locations.map{try LibraryScanner.digest($0.exe)}
        for game in existing{if try game.locations.contains(where:{try hashes.contains(LibraryScanner.digest($0.exe))}){return "Already in your library: "+game.id}}
        if u.path.hasPrefix(paths.games.path+"/"){return "Refresh"}
        let dest=paths.games.appendingPathComponent(name ?? u.lastPathComponent)
        guard !dest.exists else{throw HelperError.message("A different folder named \(dest.lastPathComponent) is already installed. No files were overwritten.")}
        try fm.createDirectory(at:paths.games,withIntermediateDirectories:true)
        let stage=paths.games.appendingPathComponent(".incoming-"+UUID().uuidString)
        do{let r=try NativeRunner().run(URL(fileURLWithPath:"/bin/cp"),["-cR",u.path,stage.path]);guard r.status==0 else{throw HelperError.message("Copying failed. Check available disk space.")};try fm.moveItem(at:stage,to:dest)}catch{try? fm.removeItem(at:stage);throw error}
        return "Added "+candidate.title
    }
    static func safeMember(_ name:String)->Bool {
        let s=name.replacingOccurrences(of:"\\",with:"/")
        return !s.isEmpty && !s.hasPrefix("/") && !s.contains(":") && !s.components(separatedBy:"/").contains("..") && !s.contains("\0")
    }
    static func archiveStamp(_ file:URL)->String? {
        var probe=file;probe.removeAllCachedResourceValues()
        guard let v=try? probe.resourceValues(forKeys:[.fileSizeKey,.contentModificationDateKey,.isRegularFileKey,.isSymbolicLinkKey]),v.isRegularFile==true,v.isSymbolicLink != true,let date=v.contentModificationDate,Date().timeIntervalSince(date)>60 else{return nil}
        return "\(v.fileSize ?? 0):\(date.timeIntervalSince1970)"
    }
    static func importZIP(_ archive:URL,paths:AppPaths,existing:[Game])throws->String {
        let lock=try LaunchLock(paths.bottle.appendingPathComponent(".helper-import.lock"));defer{withExtendedLifetime(lock){}}
        let runner=NativeRunner()
        let listing=try runner.run(URL(fileURLWithPath:"/usr/bin/unzip"),["-Z1",archive.path])
        let members=listing.output.components(separatedBy:.newlines).filter{!$0.isEmpty}
        guard listing.status==0,!members.isEmpty,members.allSatisfy(safeMember) else{throw HelperError.message("The ZIP has invalid paths or cannot be read. It was left unchanged.")}
        let details=try runner.run(URL(fileURLWithPath:"/usr/bin/zipinfo"),["-l",archive.path])
        guard details.status==0,!details.output.components(separatedBy:.newlines).contains(where:{$0.hasPrefix("l")}) else{throw HelperError.message("ZIPs containing symbolic links need manual extraction.")}
        let entries=details.output.components(separatedBy:.newlines).filter{$0.hasPrefix("-")}
        let unpacked=entries.reduce(Int64(0)){sum,line in let c=line.split(whereSeparator:{$0.isWhitespace});return sum+(c.count>3 ? Int64(c[3]) ?? 0:0)}
        if let values=try? paths.games.resourceValues(forKeys:[.volumeAvailableCapacityKey]),let available=values.volumeAvailableCapacity,unpacked>Int64(available)/2{throw HelperError.message("There isn’t enough free space to extract and install this ZIP.")}
        let staging=paths.support.appendingPathComponent("Import Staging/"+UUID().uuidString)
        try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:staging)}
        // -P with an empty password prevents a password prompt from hanging background work.
        let extraction=try runner.run(URL(fileURLWithPath:"/usr/bin/unzip"),["-qq","-o","-P","",archive.path,"-d",staging.path])
        guard extraction.status==0 else{throw HelperError.message("Couldn’t extract this ZIP. Password-protected, damaged or split archives need manual extraction.")}
        return try add(staging,paths:paths,existing:existing,name:archive.deletingPathExtension().lastPathComponent)
    }
}
