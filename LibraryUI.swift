import SwiftUI
import AppKit

extension Color {
    init(hex:UInt32){self.init(.sRGB,red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255,opacity:1)}
}
enum Theme {
    static let base=Color(hex:0x0C1119),panel=Color(hex:0x131D29),raised=Color(hex:0x1B2936),mint=Color(hex:0xA1F3C6),text=Color(hex:0xF2F1EB),muted=Color(hex:0x9AA9B8),line=Color.white.opacity(0.085)
}
struct MintButton:ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var secondary=false
    func makeBody(configuration:Configuration)->some View {configuration.label.font(.system(size:13,weight:.semibold)).padding(.horizontal,19).padding(.vertical,12).foregroundStyle(secondary ? Theme.text:Theme.base).background(secondary ? Theme.raised:Theme.mint,in:RoundedRectangle(cornerRadius:11)).opacity(!enabled ? 0.4:configuration.isPressed ? 0.75:1)}
}
struct QuietButton:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {configuration.label.foregroundStyle(Theme.muted).padding(9).background(configuration.isPressed ? Color.white.opacity(0.1):Color.clear,in:RoundedRectangle(cornerRadius:8))}
}
struct Tag:View {
    let text:String;var tint:Color=Theme.muted
    var body:some View {Text(text).font(.system(size:10,weight:.semibold)).tracking(0.4).padding(.horizontal,9).padding(.vertical,5).background(tint.opacity(0.1),in:Capsule()).foregroundStyle(tint).overlay(Capsule().stroke(tint.opacity(0.16),lineWidth:1))}
}
struct Artwork:View {
    let game:Game;var hero=false
    @State private var downloaded:URL?
    private var bundled:URL?{let u=Bundle.main.resourceURL?.appendingPathComponent("Artwork/"+game.artworkKey+(hero ? "-hero.jpg":"-cover.jpg"));return u?.exists==true ? u:nil}
    private var file:URL?{bundled ?? downloaded}
    var body:some View {GeometryReader{geo in
        if let f=file,let image=NSImage(contentsOf:f){Image(nsImage:image).resizable().scaledToFill().frame(width:geo.size.width,height:geo.size.height).clipped()}
        else {ZStack{LinearGradient(colors:[Theme.raised,Theme.panel],startPoint:.topLeading,endPoint:.bottomTrailing);Image(systemName:game.symbol).font(.system(size:56,weight:.light)).foregroundStyle(Theme.mint.opacity(0.65))}.frame(width:geo.size.width,height:geo.size.height)}
    }.task(id:game.id+(hero ? "hero":"cover")){downloaded=nil;if bundled==nil{downloaded=await SteamArtwork.shared.file(for:game,hero:hero)}}}
}
struct Sidebar:View {
    @ObservedObject var store:LibraryStore
    var body:some View {VStack(alignment:.leading,spacing:0){
        HStack(spacing:11){if let u=Bundle.main.url(forResource:"Mark",withExtension:"png"),let im=NSImage(contentsOf:u){Image(nsImage:im).resizable().frame(width:34,height:34).clipShape(RoundedRectangle(cornerRadius:8))}else{Image(systemName:"play.square.fill").font(.system(size:30)).foregroundStyle(Theme.mint)};VStack(alignment:.leading,spacing:2){Text("MANKER").font(.system(size:16,weight:.bold)).tracking(2.7);Text("GAME LIBRARY").font(.system(size:8,weight:.medium)).tracking(2.2).foregroundStyle(Theme.muted)}}.padding(.bottom,38)
        Text("COLLECTION").font(.system(size:9,weight:.semibold)).tracking(2).foregroundStyle(Theme.muted).padding(.horizontal,13).padding(.bottom,12)
        nav("Library","square.grid.2x2",count:store.games.count)
        nav("Favorites","heart",count:store.games.filter{store.saved($0).favorite}.count)
        nav("Recently played","clock",count:nil)
        Spacer()
        VStack(alignment:.leading,spacing:13){
            HStack{Circle().fill(store.steamRunning ? Theme.mint:Theme.muted).frame(width:6,height:6);Text(!store.runtimeReady ? "Setup needed":!store.processesKnown ? "Checking Steam":store.steamRunning ? "Steam process running":"Steam is closed").font(.system(size:11,weight:.medium));Spacer()}
            Button(action:{if store.runtimeReady{store.openSteam()}else{store.openConnection()}}){HStack{Text(!store.runtimeReady ? "Set up Manker":store.steamRunning ? "Show Steam":"Open Steam");Spacer();Image(systemName:"arrow.up.right")}.font(.system(size:11,weight:.medium))}.buttonStyle(.plain).foregroundStyle(Theme.muted).disabled(store.busy)
            Toggle("Keep ready quietly",isOn:Binding(get:{store.data.keepSteamReady},set:{store.setKeepSteam($0)})).toggleStyle(.switch).controlSize(.mini).font(.system(size:10)).help("While this helper is open, silently restart Steam if it closes. Login and update windows may still appear.")
        }.padding(15).background(Theme.raised.opacity(0.55),in:RoundedRectangle(cornerRadius:13))
        Divider().overlay(Theme.line).padding(.vertical,20)
        Button{NSWorkspace.shared.open(store.paths.games)}label:{Label("Games folder",systemImage:"folder").font(.system(size:12))}.buttonStyle(QuietButton())
        Button(action:store.openConnection){Label("Connection setup",systemImage:"shippingbox").font(.system(size:12))}.buttonStyle(QuietButton())
        Button{store.downloadsOpen=true}label:{Label("Downloads & automation",systemImage:"tray.and.arrow.down").font(.system(size:12))}.buttonStyle(QuietButton())
        Button{store.infoOpen=true}label:{Label("Settings & compatibility",systemImage:"gearshape").font(.system(size:12))}.buttonStyle(QuietButton())
        HStack{Text("MANKER LIBRARY").font(.system(size:8,weight:.semibold)).tracking(1);Spacer();Text("2.3").font(.system(size:9))}.foregroundStyle(Theme.muted.opacity(0.55)).padding(.top,18).padding(.horizontal,9)
    }.padding(.horizontal,20).padding(.top,47).padding(.bottom,24).frame(width:212).background(Theme.panel.opacity(0.63)).overlay(alignment:.trailing){Rectangle().fill(Theme.line).frame(width:1)}}
    func nav(_ title:String,_ icon:String,count:Int?)->some View {Button{store.filter=title;store.search=""}label:{HStack(spacing:12){Image(systemName:icon).font(.system(size:14)).frame(width:18);Text(title).font(.system(size:12,weight:.medium));Spacer();if let count{Text(String(count)).font(.system(size:10,weight:.semibold)).foregroundStyle(store.filter==title ? Theme.mint:Theme.muted)}}.padding(.horizontal,13).padding(.vertical,13).foregroundStyle(store.filter==title ? Theme.text:Theme.muted).background(store.filter==title ? Theme.mint.opacity(0.09):Color.clear,in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain).padding(.bottom,5)}
}
struct LibraryView:View {
    @ObservedObject var store:LibraryStore
    @FocusState private var searchFocused:Bool
    var body:some View {HStack(spacing:0){Sidebar(store:store);VStack(spacing:0){topbar;ScrollView{VStack(alignment:.leading,spacing:25){heading;if store.visible.isEmpty{empty}else{if let g=store.selected,store.visible.contains(where:{$0.id==g.id}){Hero(game:g,store:store)};grid}}.padding(.horizontal,32).padding(.top,19).padding(.bottom,28)};statusbar}}.background(background).foregroundStyle(Theme.text).preferredColorScheme(.dark)
        .sheet(isPresented:$store.settingsOpen){if let g=store.selected{GameSettingsView(game:g,store:store)}}
        .sheet(isPresented:$store.infoOpen){AboutView(store:store)}
        .sheet(isPresented:$store.downloadsOpen){DownloadsSetupView(store:store)}
        .sheet(isPresented:$store.connectionOpen){ConnectionSetupView(store:store)}
        .alert("Couldn’t complete that action",isPresented:Binding(get:{store.error != nil},set:{if !$0{store.error=nil}})){Button("OK",role:.cancel){store.error=nil}}message:{Text(store.error ?? "")}
        .onChange(of:store.visible.map(\.id)){_,ids in if !ids.contains(store.selectedID ?? ""){store.selectedID=ids.first}}
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("FocusLibrarySearch"))){_ in searchFocused=true}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in store.checkProcesses();store.refreshMicrophonePermission()}
    }
    var background:some View{ZStack{Theme.base;RadialGradient(colors:[Color(hex:0x1A3338).opacity(0.5),.clear],center:.topTrailing,startRadius:0,endRadius:700)}}
    var topbar:some View{HStack(spacing:16){HStack(spacing:8){Image(systemName:"magnifyingglass").font(.system(size:12));TextField("Find a game",text:$store.search).textFieldStyle(.plain).font(.system(size:12)).accessibilityLabel("Find a game").focused($searchFocused);if !store.search.isEmpty{Button{store.search=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}}.foregroundStyle(Theme.muted).padding(11).frame(maxWidth:285).background(Color.white.opacity(0.045),in:RoundedRectangle(cornerRadius:10));Spacer();Button{if store.data.watchFolder==nil{store.downloadsOpen=true}else{store.scanDownloads(force:true)}}label:{Label("Scan downloads",systemImage:"tray.and.arrow.down").font(.system(size:11,weight:.medium))}.buttonStyle(QuietButton()).disabled(store.busy);Button(action:store.refresh){Image(systemName:"arrow.clockwise").font(.system(size:13))}.buttonStyle(QuietButton()).help("Refresh library").accessibilityLabel("Refresh library").disabled(store.busy);Menu{Button("Add extracted game folder…",action:store.chooseFolder);Button("Run Windows installer…",action:store.installer);Divider();Button("Set up automatic imports…"){store.downloadsOpen=true}}label:{Label("Add game",systemImage:"plus").font(.system(size:12,weight:.semibold)).padding(.horizontal,15).padding(.vertical,10).background(Theme.text,in:RoundedRectangle(cornerRadius:10)).foregroundStyle(Theme.base)}.menuStyle(.borderlessButton).fixedSize().disabled(store.busy)}.padding(.horizontal,32).padding(.top,38).padding(.bottom,18).background(Theme.base.opacity(0.25))}
    var heading:some View{HStack(alignment:.lastTextBaseline){VStack(alignment:.leading,spacing:7){Text(store.filter=="Library" ? "Make time to play.":store.filter).font(.system(size:30,weight:.semibold,design:.rounded)).tracking(-0.7);Text(store.filter=="Library" ? "Your games. Thoughtfully set up. Ready when you are.":"A little less searching. A little more playing.").font(.system(size:12)).foregroundStyle(Theme.muted)};Spacer();Text("\(store.visible.count) \(store.visible.count==1 ? "GAME":"GAMES")").font(.system(size:9,weight:.semibold)).tracking(1.7).foregroundStyle(Theme.muted)}}
    var grid:some View{VStack(alignment:.leading,spacing:14){HStack{Text("IN YOUR COLLECTION").font(.system(size:9,weight:.semibold)).tracking(1.9).foregroundStyle(Theme.muted);Spacer();if store.duplicateLocations>0{Button{store.infoOpen=true}label:{Label("Duplicates grouped",systemImage:"checkmark.circle").font(.system(size:10))}.buttonStyle(.plain).foregroundStyle(Theme.muted)}};LazyVGrid(columns:[GridItem(.adaptive(minimum:215,maximum:340),spacing:17)],spacing:20){ForEach(store.visible){g in GameCard(game:g,store:store)}}}}
    var empty:some View{VStack(spacing:15){Image(systemName:store.search.isEmpty ? "square.stack.3d.up":"magnifyingglass").font(.system(size:40,weight:.ultraLight)).foregroundStyle(Theme.mint);Text(store.search.isEmpty ? (store.filter=="Favorites" ? "Keep your favorites close.":store.filter=="Recently played" ? "Your next game starts here.":"A home for your games."):"No games found").font(.system(size:23,weight:.medium));Text(store.search.isEmpty ? "Add an extracted game folder, or choose a game from your library.":"Try a different title or clear the search.").font(.system(size:12)).foregroundStyle(Theme.muted);if store.filter=="Library" && store.search.isEmpty{Button("Add your first game",action:store.chooseFolder).buttonStyle(MintButton())}else{Button("Show all games"){store.search="";store.filter="Library"}.buttonStyle(MintButton(secondary:true))}}.frame(maxWidth:.infinity).padding(.vertical,90)}
    var statusbar:some View{HStack(spacing:10){if store.busy{ProgressView().controlSize(.small).scaleEffect(0.75)}else{Circle().fill(Theme.mint.opacity(0.65)).frame(width:5,height:5)};Text(store.status).font(.system(size:10)).lineLimit(1);Spacer();Text("⌘F Find    ·    ⌘, Settings").font(.system(size:9)).foregroundStyle(Theme.muted.opacity(0.6))}.foregroundStyle(Theme.muted).padding(.horizontal,32).padding(.vertical,13).background(Theme.panel.opacity(0.5)).overlay(alignment:.top){Rectangle().fill(Theme.line).frame(height:1)}}
}
struct Hero:View {
    let game:Game;@ObservedObject var store:LibraryStore
    var active:Bool{store.running.contains(game.id)}
    var body:some View{ZStack(alignment:.leading){Artwork(game:game,hero:true);LinearGradient(stops:[.init(color:Theme.base.opacity(0.97),location:0),.init(color:Theme.base.opacity(0.72),location:0.42),.init(color:Theme.base.opacity(0.08),location:1)],startPoint:.leading,endPoint:.trailing);LinearGradient(colors:[.clear,Theme.base.opacity(0.45)],startPoint:.top,endPoint:.bottom)
        VStack(alignment:.leading,spacing:13){HStack(spacing:7){Tag(text:active ? "NOW PLAYING":"READY TO PLAY",tint:Theme.mint);Tag(text:game.engine.rawValue.uppercased())};Text(game.title).font(.system(size:37,weight:.bold,design:.rounded)).tracking(-1).lineLimit(2).minimumScaleFactor(0.7);Text(game.subtitle).font(.system(size:13)).foregroundStyle(Theme.text.opacity(0.72));HStack(spacing:9){Button{active ? store.stop(game,force:false):store.play(game)}label:{Label(active ? "Quit game":"Play now",systemImage:active ? "stop.fill":"play.fill")}.buttonStyle(MintButton()).disabled(store.busy);Button{store.settingsOpen=true}label:{Label("Game settings",systemImage:"slider.horizontal.3")}.buttonStyle(MintButton(secondary:true));Button{store.favorite(game)}label:{Image(systemName:store.saved(game).favorite ? "heart.fill":"heart").font(.system(size:16)).foregroundStyle(store.saved(game).favorite ? Theme.mint:Theme.text).frame(width:39,height:39).background(Color.white.opacity(0.07),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain).help("Toggle favorite")}.padding(.top,5)
        }.padding(30).frame(maxWidth:590,alignment:.leading)
    }.frame(height:260).clipShape(RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).stroke(Theme.line,lineWidth:1)).accessibilityElement(children:.contain)}
}
struct GameCard:View {
    let game:Game;@ObservedObject var store:LibraryStore
    @State var hovered=false
    var selected:Bool{store.selectedID==game.id}
    var body:some View {Button{withAnimation(.easeOut(duration:0.16)){store.select(game)}}label:{VStack(alignment:.leading,spacing:0){ZStack(alignment:.topTrailing){Artwork(game:game).frame(height:125);if store.running.contains(game.id){Tag(text:"RUNNING",tint:Theme.mint).padding(10)}else if store.saved(game).favorite{Image(systemName:"heart.fill").font(.system(size:11)).foregroundStyle(Theme.mint).padding(9).background(Theme.base.opacity(0.6),in:Circle()).padding(9)}};VStack(alignment:.leading,spacing:7){HStack{Text(game.title).font(.system(size:13,weight:.semibold)).lineLimit(1);Spacer(minLength:3);Image(systemName:selected ? "checkmark.circle.fill":"arrow.up.right").font(.system(size:11)).foregroundStyle(selected ? Theme.mint:Theme.muted)};HStack{Text(game.engine.rawValue).font(.system(size:10));Spacer();Text(store.saved(game).lastPlayed.map{DateFormatter.localizedString(from:$0,dateStyle:.short,timeStyle:.none)} ?? "Not played yet").font(.system(size:9))}.foregroundStyle(Theme.muted)}.padding(14)}.background(hovered ? Theme.raised:Theme.panel).clipShape(RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).stroke(selected ? Theme.mint.opacity(0.7):Theme.line,lineWidth:selected ? 1.5:1)).shadow(color:.black.opacity(hovered ? 0.3:0.1),radius:12,y:5).offset(y:hovered ? -3:0)}.buttonStyle(.plain).onHover{inside in withAnimation(.easeOut(duration:0.15)){hovered=inside}}.accessibilityLabel("Select "+game.title).contextMenu{Button("Play"){store.play(game)}.disabled(store.busy || store.running.contains(game.id));Button("Game settings"){store.select(game);store.settingsOpen=true};Button(store.saved(game).favorite ? "Remove favorite":"Add favorite"){store.favorite(game)};Divider();Button("Show in Finder"){store.reveal(game)};if store.running.contains(game.id){Button("Quit game"){store.stop(game,force:false)};Button("Force Quit…",role:.destructive){store.stop(game,force:true)}}}}
}
struct Segments<Value:Hashable>:View {
    var choices:[Value];var label:(Value)->String;@Binding var selection:Value
    var body:some View {HStack(spacing:4){ForEach(choices,id:\.self){value in Button{selection=value}label:{Text(label(value)).font(.system(size:11,weight:.semibold)).frame(maxWidth:.infinity).padding(.vertical,9).padding(.horizontal,9).foregroundStyle(selection==value ? Theme.base:Theme.muted).background(selection==value ? Theme.mint:Color.clear,in:RoundedRectangle(cornerRadius:8))}.buttonStyle(.plain).accessibilityValue(selection==value ? "Selected":"")}}.padding(4).background(Theme.base.opacity(0.7),in:RoundedRectangle(cornerRadius:11)).overlay(RoundedRectangle(cornerRadius:11).stroke(Theme.line))}
}
struct SettingBlock<Content:View>:View {
    let title:String;var subtitle:String?=nil;@ViewBuilder var content:()->Content
    var body:some View{VStack(alignment:.leading,spacing:15){VStack(alignment:.leading,spacing:5){Text(title).font(.system(size:13,weight:.semibold));if let subtitle{Text(subtitle).font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)}};content()}.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(Theme.panel,in:RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).stroke(Theme.line))}
}
struct GameSettingsView:View {
    let game:Game;@ObservedObject var store:LibraryStore
    @State var tab="Play settings"
    var config:GameSettings{store.settings(game)}
    var body:some View{VStack(spacing:0){HStack(alignment:.top){VStack(alignment:.leading,spacing:6){Text(game.title).font(.system(size:25,weight:.semibold,design:.rounded));Text("GAME SETTINGS").font(.system(size:9,weight:.semibold)).tracking(2).foregroundStyle(Theme.muted)};Spacer();Button("Done"){store.settingsOpen=false}.buttonStyle(MintButton(secondary:true)).keyboardShortcut(.cancelAction)}.padding(26);Segments(choices:["Play settings","Files & installations"],label:{$0},selection:$tab).padding(.horizontal,26).padding(.bottom,20)
        ScrollView{VStack(alignment:.leading,spacing:15){if tab=="Play settings"{playSettings}else{fileSettings}}.padding(.horizontal,26).padding(.bottom,24)}
        HStack{Text("Changes save automatically and apply next launch.").font(.system(size:10)).foregroundStyle(Theme.muted);Spacer();Button("Restore recommended"){store.reset(game)}.buttonStyle(.plain).font(.system(size:11,weight:.medium)).foregroundStyle(Theme.mint)}.padding(22).background(Theme.panel)
    }.frame(width:720,height:690).background(Theme.base).foregroundStyle(Theme.text).preferredColorScheme(.dark)}
    var playSettings:some View{Group{
        HStack(alignment:.top,spacing:11){Image(systemName:"sparkles").foregroundStyle(Theme.mint);VStack(alignment:.leading,spacing:6){Text("A thoughtful starting point").font(.system(size:12,weight:.semibold));Text(Profiles.reason(game)).font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)}}.padding(17).frame(maxWidth:.infinity,alignment:.leading).background(Theme.mint.opacity(0.055),in:RoundedRectangle(cornerRadius:12))
        SettingBlock(title:"Quality preset",subtitle:"Auto is a starting estimate for \(HardwareProfile.current.chip) · \(HardwareProfile.current.memoryGB) GB memory. It is not a benchmark."){
            Picker("Preset",selection:store.settingBinding(game,\.quality)){ForEach(QualityPreset.allCases,id:\.self){Text($0 == .automatic ? "Auto · \(HardwareProfile.current.recommended.rawValue) for this Mac":$0.rawValue).tag($0)}}.disabled(game.engine == .unknown)
            Text(QualityPresets.explanation(game,config)).font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)
        }
        SettingBlock(title:"Display",subtitle:"Windowed mode gives you a title bar and minimise controls. Games can also have their own display settings."){
            Segments(choices:DisplayMode.allCases,label:{$0.rawValue},selection:store.settingBinding(game,\.display))
            if true{Picker(config.display == .windowed ? "Window size":"Render resolution",selection:store.settingBinding(game,\.resolution)){ForEach(["Match preset","960 × 540","1280 × 720","1440 × 900","1600 × 900","1512 × 982","1920 × 1080","2560 × 1440"],id:\.self){Text($0).tag($0)}}.font(.system(size:12))}
        }
        if game.engine == .godot {SettingBlock(title:"Graphics",subtitle:"Godot uses its own renderer. Unity’s single-threaded switch and CrossOver’s DirectX choices are not applied to this game."){
            Picker("Renderer",selection:store.settingBinding(game,\.godotRenderer)){Text("Game default (recommended)").tag("Game default");Text("Forward+ · Vulkan").tag("forward_plus");Text("Mobile · Vulkan").tag("mobile");Text("Compatibility · OpenGL").tag("gl_compatibility")}
            Picker("Audio buffer",selection:store.settingBinding(game,\.audioBuffer)){ForEach(["Game default","30 ms","60 ms","100 ms"],id:\.self){Text($0).tag($0)}}
        }}else{SettingBlock(title:"Graphics",subtitle:"Windowed and fullscreen modes remember separate choices. Recommended uses this game’s profile; CrossOver Auto uses CodeWeavers’ database."){
            Picker(config.display == .windowed ? "Windowed graphics":"Fullscreen graphics",selection:store.settingBinding(game,config.display == .windowed ? \.graphics:\.fullscreenGraphics)){ForEach(Graphics.allCases,id:\.self){Text($0.rawValue).tag($0)}}.id(config.display == .windowed ? "windowed-graphics":"fullscreen-graphics")
            HStack{Text("Applies on next launch").font(.system(size:10)).foregroundStyle(Theme.muted);Spacer();Tag(text:Profiles.backend(game,config).uppercased(),tint:Theme.mint)}
            if game.engine == .unity{Divider().overlay(Theme.line);Toggle("Single-threaded rendering",isOn:store.settingBinding(game,\.singleThread)).toggleStyle(.switch).font(.system(size:12));Text("Can avoid some Unity freezes. Keep the engine default for new games; enable it when a game needs it.").font(.system(size:10)).foregroundStyle(Theme.muted)}
        }}
        SettingBlock(title:"Steam & launch",subtitle:"When enabled, Steam is checked inside the shared game bottle. An existing session is reused; a closed Steam session is started once."){
            Toggle("Start Steam only when needed",isOn:store.settingBinding(game,\.manageSteam)).toggleStyle(.switch).font(.system(size:12))
            if store.location(game).launcher != nil{Toggle("Use the supplied game launcher",isOn:store.settingBinding(game,\.useScript)).toggleStyle(.switch).font(.system(size:12));Text("The original BAT stays intact. Choose off to launch the EXE directly.").font(.system(size:10)).foregroundStyle(Theme.muted)}
        }
        SettingBlock(title:"Audio & voice",subtitle:"Sound devices are shared by the shared game bottle. The helper leaves your audio route in place; microphone access is requested only when a game needs it."){
            Button("Open Mac sound settings"){NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.Sound-Settings.extension")!)}.buttonStyle(MintButton(secondary:true))
            Text("For Bluetooth headset issues, using the MacBook microphone can keep headphone playback stable. Audio-processing apps may change the headset’s format.").font(.system(size:10)).foregroundStyle(Theme.muted)
        }
        if game.id=="machineparty"{HStack(alignment:.top){Image(systemName:"headphones");Text(store.airbandRunning ? "Airband is running. It previously changed the AirPods format and interrupted this game’s audio. Quit Airband if sound drops after the intro.":"AirPods tip: Airband previously interrupted this game’s audio. Leave it closed if the problem returns; use the MacBook microphone for voice input.").fixedSize(horizontal:false,vertical:true)}.font(.system(size:11)).foregroundStyle(Theme.muted).padding(16).background(Color.orange.opacity(0.06),in:RoundedRectangle(cornerRadius:12))}
        DisclosureGroup("Extra launch arguments") {VStack(alignment:.leading,spacing:8){if game.engine == .unity && !["yapyap","ghostjanitors"].contains(game.id){TextField("Exact Unity quality-level name (optional)",text:store.settingBinding(game,\.unityQualityName)).textFieldStyle(.roundedBorder)};TextField("Optional arguments",text:store.settingBinding(game,\.extraArguments)).textFieldStyle(.roundedBorder).font(.system(size:11,design:.monospaced));Text("Use game-supported options only. Quotes group words; shell commands are not evaluated.").font(.system(size:10)).foregroundStyle(Theme.muted)}.padding(.top,8)}.font(.system(size:12)).padding(17).background(Theme.panel,in:RoundedRectangle(cornerRadius:12))
    }}
    var fileSettings:some View{Group{
        SettingBlock(title:"One game. One library entry.",subtitle:"Launchers, internal game EXEs and duplicate installations are grouped here. Original files are preserved."){
            Text("\(game.locations.count) installation\(game.locations.count==1 ? "":"s") found").font(.system(size:12,weight:.medium))
            if game.locations.count>1 {Picker("Launch from",selection:Binding(get:{store.location(game).exe.path},set:{store.setLocation(game,$0)})){ForEach(game.locations,id:\.exe){l in Text(l.root.lastPathComponent).tag(l.exe.path)}}}
            Text(store.location(game).exe.path.replacingOccurrences(of:FileManager.default.homeDirectoryForCurrentUser.path,with:"~")).font(.system(size:10,design:.monospaced)).foregroundStyle(Theme.muted).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            HStack{Button("Show game files"){store.reveal(game)};Button("Open launch log"){store.openLog(game)}}.buttonStyle(MintButton(secondary:true))
        }
        SettingBlock(title:"Session controls",subtitle:"Quit asks the game to close normally. Force Quit is available if it stops responding and asks before discarding unsaved progress."){
            HStack{Button("Quit game"){store.stop(game,force:false)};Button("Force Quit…"){store.stop(game,force:true)}}.buttonStyle(MintButton(secondary:true)).disabled(store.busy || !store.running.contains(game.id))
            Text("Steam and other games stay open.").font(.system(size:10)).foregroundStyle(Theme.muted)
        }
    }}
}
struct AboutView:View {
    @ObservedObject var store:LibraryStore
    var body:some View{VStack(alignment:.leading,spacing:22){HStack{Text("Your space. Your settings.").font(.system(size:25,weight:.semibold,design:.rounded));Spacer();Button("Done"){store.infoOpen=false}.buttonStyle(MintButton(secondary:true))};Text("Manker 2.3").font(.system(size:12,weight:.medium)).foregroundStyle(Theme.mint)
        Text("A personal home for your Windows games on Mac. Your library stays clean, settings follow each game, and Steam is reused whenever it is already running.").font(.system(size:13)).foregroundStyle(Theme.muted)
        Divider().overlay(Theme.line)
        Label("\(store.hiddenLaunchers) supporting launch files kept out of your library",systemImage:"square.stack.3d.up").font(.system(size:12));Label("\(store.duplicateLocations) additional installations grouped without deleting files",systemImage:"checkmark.circle").font(.system(size:12))
        Toggle("Start Steam without its library window",isOn:Binding(get:{store.data.silentSteam},set:{store.data.silentSteam=$0;store.save()})).toggleStyle(.switch).font(.system(size:12))
        Text("Keep ready quietly works while the helper is open, including after its library window is closed. Steam’s silent-start option applies when Steam next starts; sign-in or update prompts can still appear. This does not add a login item to macOS.").font(.system(size:11)).foregroundStyle(Theme.muted)
        VStack(alignment:.leading,spacing:12){Text("Microphone & voice").font(.system(size:14,weight:.semibold));MicrophoneControls(store:store)}.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(Theme.panel,in:RoundedRectangle(cornerRadius:13))
        Text("Recommended settings combine official engine guidance with the combinations you verified on this Mac. An untested game starts conservatively; its gameplay and online services still need checking.").font(.system(size:12)).foregroundStyle(Theme.muted)
        HStack{Link("CrossOver graphics guide",destination:URL(string:"https://support.codeweavers.com/en_US/advanced-settings-in-crossover-mac")!);Link("Unity launch options",destination:URL(string:"https://docs.unity3d.com/2022.3/Documentation/Manual/PlayerCommandLineArguments.html")!);Link("Godot launch options",destination:URL(string:"https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html")!)}.font(.system(size:11)).tint(Theme.mint)
        Text("Game artwork belongs to its respective creators and is sourced from the official Steam product pages. The library works offline after installation.").font(.system(size:10)).foregroundStyle(Theme.muted.opacity(0.8))
    }.padding(30).frame(width:660).background(Theme.base).foregroundStyle(Theme.text).preferredColorScheme(.dark)}
}

struct DownloadsSetupView:View {
    @ObservedObject var store:LibraryStore
    var body:some View {VStack(alignment:.leading,spacing:20){
        HStack{Image(systemName:"tray.and.arrow.down.fill").font(.system(size:27)).foregroundStyle(Theme.mint);Spacer();Button(store.data.watchFolder==nil ? "Set up later":"Done",action:store.finishDownloadsSetup).buttonStyle(MintButton(secondary:true))}
        Text("Your downloads. Ready to play.").font(.system(size:27,weight:.semibold,design:.rounded))
        Text("Choose where you save your game downloads. We’ll check for completed ZIPs, extract them, find the game and bring it into your library—with artwork.").font(.system(size:13)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)
        VStack(alignment:.leading,spacing:13){
            Label(store.data.watchFolder.map{URL(fileURLWithPath:$0).lastPathComponent} ?? "No downloads folder selected",systemImage:"folder.fill").font(.system(size:14,weight:.medium))
            if let path=store.data.watchFolder{Text(path).font(.system(size:10)).foregroundStyle(Theme.muted).textSelection(.enabled).lineLimit(2)}
            Button(store.data.watchFolder==nil ? "Choose downloads folder…":"Change folder…",action:store.chooseDownloadsFolder).buttonStyle(MintButton())
            Toggle("Automatically import completed ZIPs",isOn:Binding(get:{store.data.autoImport},set:store.setAutoImport)).toggleStyle(.switch).font(.system(size:12)).disabled(store.data.watchFolder==nil)
        }.padding(20).frame(maxWidth:.infinity,alignment:.leading).background(Theme.panel,in:RoundedRectangle(cornerRadius:15))
        Text(store.downloadStatus).font(.system(size:12)).foregroundStyle(Theme.mint).fixedSize(horizontal:false,vertical:true)
        if store.data.watchFolder != nil{HStack{Button("Scan now"){store.scanDownloads(force:true)};if !store.data.failedArchives.isEmpty{Button("Retry failed ZIPs",action:store.retryDownloads)}}.buttonStyle(MintButton(secondary:true)).disabled(store.busy)}
        Text("Checks run every 12 hours while the helper is open, even with its library window closed. Only ZIPs directly inside this folder are watched. Downloads must be unchanged for at least a minute. Original ZIPs stay in place; existing games aren’t copied again. Password-protected, split archives and installer-only downloads need manual attention.").font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)
        Text("Artwork is matched against official Steam titles and cached for offline use. Unmatched games keep a placeholder; no account or sign-in is needed.").font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)
    }.padding(30).frame(width:590).background(Theme.base).foregroundStyle(Theme.text).preferredColorScheme(.dark)}
}
