import Foundation

struct ArtworkMetadata:Codable,Sendable {var appID:Int;var title:String;var cover:URL;var hero:URL}
actor SteamArtwork {
    static let shared=SteamArtwork()
    let cache:URL
    var metadataTasks:[String:Task<ArtworkMetadata?,Never>]=[:]
    var imageTasks:[String:Task<URL?,Never>]=[:]
    init(cache:URL=AppPaths.live.support.appendingPathComponent("Artwork")){self.cache=cache}
    nonisolated static func normalized(_ title:String)->String {
        title.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX")).replacingOccurrences(of:"&",with:"and").unicodeScalars.filter{CharacterSet.alphanumerics.contains($0)}.map(String.init).joined()
    }
    nonisolated static func searchNames(_ game:Game)->[String] {
        var names=game.locations.map{$0.root.lastPathComponent.replacingOccurrences(of:"-AnkerGames",with:"",options:.caseInsensitive).replacingOccurrences(of:"_",with:" ").replacingOccurrences(of:"-",with:" ")}
        names.append(game.title)
        return names.reduce(into:[String]()){if !$0.contains($1){$0.append($1)}}
    }
    nonisolated static func matchedID(_ items:[(Int,String)],name:String)->Int? {
        let matches=items.filter{normalized($0.1)==normalized(name)}
        return matches.count==1 ? matches[0].0:nil
    }
    nonisolated static func trustedImage(_ url:URL)->Bool {
        guard url.scheme=="https",let h=url.host?.lowercased() else{return false}
        return h.hasSuffix(".steamstatic.com") || h.hasSuffix(".steamusercontent.com")
    }
    func file(for game:Game,hero:Bool) async->URL? {
        guard game.id.range(of:"^[a-zA-Z0-9-]+$",options:.regularExpression) != nil else{return nil}
        let key=game.id+(hero ? "-hero":"-cover"),file=cache.appendingPathComponent(key+".jpg")
        if file.exists{return file}
        if let task=imageTasks[key]{return await task.value}
        let task=Task<URL?,Never>{
            guard let metadata=await self.metadata(for:game) else{return nil}
            let source=hero ? metadata.hero:metadata.cover
            guard Self.trustedImage(source),let bytes=try? await Self.fetch(source),bytes.count>128,bytes.count<20_000_000 else{return nil}
            // Accept JPEG/PNG only; a failed request must not poison the offline cache.
            guard bytes.starts(with:[0xff,0xd8]) || bytes.starts(with:[0x89,0x50,0x4e,0x47]) else{return nil}
            do{try FileManager.default.createDirectory(at:self.cache,withIntermediateDirectories:true);try bytes.write(to:file,options:.atomic);return file}catch{return nil}
        }
        imageTasks[key]=task
        let result=await task.value
        if result==nil{imageTasks[key]=nil}
        return result
    }
    func metadata(for game:Game) async->ArtworkMetadata? {
        let file=cache.appendingPathComponent(game.id+"-metadata.json")
        if let b=try? Data(contentsOf:file),let value=try? JSONDecoder().decode(ArtworkMetadata.self,from:b){return value}
        if let task=metadataTasks[game.id]{return await task.value}
        let task=Task<ArtworkMetadata?,Never>{
            var appID=game.appID
            if appID==nil {
                for name in Self.searchNames(game) {
                    var c=URLComponents(string:"https://store.steampowered.com/api/storesearch/")!
                    c.queryItems=[.init(name:"term",value:name),.init(name:"l",value:"english"),.init(name:"cc",value:"gb")]
                    guard let u=c.url,let b=try? await Self.fetch(u),let obj=(try? JSONSerialization.jsonObject(with:b)) as? [String:Any],let items=obj["items"] as? [[String:Any]] else{continue}
                    let candidates=items.compactMap{v->(Int,String)? in guard let id=v["id"] as? Int,let title=v["name"] as? String else{return nil};return (id,title)}
                    if let id=Self.matchedID(candidates,name:name){appID=id;break}
                }
            }
            guard let id=appID,let b=try? await Self.fetch(URL(string:"https://store.steampowered.com/api/appdetails?appids=\(id)&l=english")!),let obj=(try? JSONSerialization.jsonObject(with:b)) as? [String:Any],let entry=obj[String(id)] as? [String:Any],entry["success"] as? Bool==true,let data=entry["data"] as? [String:Any],let name=data["name"] as? String,let header=data["header_image"] as? String,let cover=URL(string:header) else{return nil}
            let shots=data["screenshots"] as? [[String:Any]]
            let hero=URL(string:shots?.first?["path_full"] as? String ?? "") ?? cover
            let value=ArtworkMetadata(appID:id,title:name,cover:cover,hero:hero)
            guard Self.trustedImage(cover),Self.trustedImage(hero) else{return nil}
            try? FileManager.default.createDirectory(at:self.cache,withIntermediateDirectories:true)
            if let b=try? JSONEncoder().encode(value){try? b.write(to:file,options:.atomic)}
            return value
        }
        metadataTasks[game.id]=task
        let result=await task.value
        if result==nil{metadataTasks[game.id]=nil}
        return result
    }
    nonisolated static func fetch(_ url:URL) async throws->Data {
        var request=URLRequest(url:url);request.timeoutInterval=20
        let (data,response)=try await URLSession.shared.data(for:request)
        guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode) else{throw HelperError.message("Artwork is temporarily unavailable")}
        return data
    }
}
