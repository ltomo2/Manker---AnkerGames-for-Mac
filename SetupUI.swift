import AppKit
import SwiftUI

struct SplashView:View {
    var body:some View{ZStack{Theme.base;RadialGradient(colors:[Color(hex:0x184039).opacity(0.6),.clear],center:.center,startRadius:0,endRadius:500)
        VStack(spacing:23){if let u=Bundle.main.url(forResource:"Mark",withExtension:"png"),let im=NSImage(contentsOf:u){Image(nsImage:im).resizable().frame(width:112,height:112).clipShape(RoundedRectangle(cornerRadius:25)).shadow(color:Theme.mint.opacity(0.12),radius:45)}
            Text("MANKER").font(.system(size:33,weight:.semibold,design:.rounded)).tracking(7).foregroundStyle(Theme.text)
            Text("A little setup. A world to play.").font(.system(size:14)).foregroundStyle(Theme.muted)
            ProgressView().controlSize(.small).tint(Theme.mint).padding(.top,24)
            Text("Getting your library ready").font(.system(size:11)).foregroundStyle(Theme.muted.opacity(0.75))
        }
        VStack{Spacer();Text("YOUR GAMES. YOUR SPACE.").font(.system(size:9,weight:.medium)).tracking(2).foregroundStyle(Theme.muted.opacity(0.45)).padding(.bottom,38)}
    }.frame(maxWidth:.infinity,maxHeight:.infinity).preferredColorScheme(.dark)}
}
struct ConnectionSetupView:View {
    @ObservedObject var store:LibraryStore
    @State private var newBottleName="Manker"
    var body:some View{VStack(alignment:.leading,spacing:18){
        HStack{Label("WELCOME TO MANKER",systemImage:"sparkles").font(.system(size:10,weight:.semibold)).tracking(1.8).foregroundStyle(Theme.mint);Spacer();Button("Later",action:store.dismissConnection).buttonStyle(QuietButton()).disabled(store.setupBusy)}
        Text("Let’s make room for play.").font(.system(size:28,weight:.semibold,design:.rounded))
        Text("We’ll find CrossOver, connect a home for your Windows games, and get Steam ready. Your existing games stay in place.").font(.system(size:13)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)
        ScrollView{VStack(alignment:.leading,spacing:13){
            step("1","CrossOver",detail:store.setupApps.isEmpty ? "The engine behind your Windows games on Mac.":"Found on this Mac. Regular CrossOver and Preview are supported.",ready:store.setupApp != nil){
                if store.setupApps.isEmpty{
                    HStack{Button("Get CrossOver"){NSWorkspace.shared.open(URL(string:"https://www.codeweavers.com/crossover/download")!)}.buttonStyle(MintButton());Button("Locate app…",action:store.locateCrossOver).buttonStyle(MintButton(secondary:true))}
                    Text("CrossOver is sold separately. Its official download and trial or purchase activation are completed with CodeWeavers.").font(.system(size:10)).foregroundStyle(Theme.muted)
                }else{Picker("CrossOver app",selection:$store.setupAppPath){ForEach(store.setupApps){a in Text(a.name).tag(a.id)}}.disabled(store.setupBusy || !store.running.isEmpty).onChange(of:store.setupAppPath){_,_ in store.refreshSetupReadiness()};Button("Choose another app…",action:store.locateCrossOver).font(.system(size:11)).buttonStyle(.plain).foregroundStyle(Theme.mint)}
            }
            step("2","A home for your games",detail:"Use an existing 64-bit bottle, or let Manker create one.",ready:store.setupBottleReady){
                Picker("Game bottle",selection:$store.setupBottleChoice){Text("Create a new bottle").tag("__new__");ForEach(store.setupBottles){b in Text(b.name+(b.is64Bit ? "":" · 32-bit")+(b.steam != nil ? " · Steam installed":"")).tag(b.name)}}.disabled(store.setupApp==nil || store.setupBusy || !store.running.isEmpty).onChange(of:store.setupBottleChoice){_,_ in store.refreshSetupReadiness()}
                if store.setupBottleChoice=="__new__"{TextField("New bottle name",text:$newBottleName).textFieldStyle(.roundedBorder).font(.system(size:12)).disabled(store.setupApp==nil || store.setupBusy || !store.running.isEmpty)}
                if !store.running.isEmpty{Text("Close running games before changing your connection.").font(.system(size:10)).foregroundStyle(Theme.muted)}
                if !store.setupBottleReady{Button(store.setupBottleChoice=="__new__" ? "Create game bottle":"Use this bottle"){store.connectSetupBottle(newName:newBottleName)}.buttonStyle(MintButton(secondary:true)).disabled(store.setupApp==nil || store.setupBusy || store.busy || !store.running.isEmpty)}
            }
            step("3","Steam, ready when you are",detail:store.setupSteamInstalled ? "Installed in your selected bottle. Your account stays in Steam.":"Needed by Steam-connected games. We’ll download Valve’s installer.",ready:store.setupSteamInstalled){
                if store.setupSteamInstalled{Button("Open Steam to sign in",action:store.openSetupSteam).buttonStyle(MintButton(secondary:true))}
                else{Button("Install Steam",action:store.installSetupSteam).buttonStyle(MintButton(secondary:true));Text("Finish the installer’s prompts and sign in yourself. Manker does not accept agreements or sign in for you.").font(.system(size:10)).foregroundStyle(Theme.muted)}
            }.disabled(!store.setupBottleReady || store.setupBusy || store.busy)
            step("4","Your microphone. Your choice.",detail:"Optional for voice chat and voice-controlled games. You can change this in Manker Settings at any time.",ready:store.microphonePermission == .allowed){MicrophoneControls(store:store)}
        }.padding(.trailing,4)}.frame(maxHeight:min(530,max(280,CGFloat(HardwareProfile.current.screenHeight)-430)))
        HStack(alignment:.top,spacing:10){if store.setupBusy{ProgressView().controlSize(.small)}else{Image(systemName:"info.circle").foregroundStyle(Theme.mint)};Text(store.setupStatus).font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)}.frame(maxWidth:.infinity,alignment:.leading)
        HStack{Button("Check again",action:store.rescanConnection).buttonStyle(MintButton(secondary:true)).disabled(store.setupBusy);Spacer();Button(store.setupSteamInstalled ? "Open my library":store.setupBottleReady ? "Continue without Steam":"Finish setup",action:store.finishConnection).buttonStyle(MintButton()).disabled(!store.setupBottleReady || store.setupBusy || store.busy)}
    }.padding(28).frame(width:650).background(Theme.base).foregroundStyle(Theme.text).preferredColorScheme(.dark).interactiveDismissDisabled(store.setupBusy)}
    func step<Content:View>(_ number:String,_ title:String,detail:String,ready:Bool,@ViewBuilder content:()->Content)->some View{
        HStack(alignment:.top,spacing:14){Text(ready ? "✓":number).font(.system(size:12,weight:.semibold)).frame(width:27,height:27).foregroundStyle(ready ? Theme.base:Theme.mint).background(ready ? Theme.mint:Theme.mint.opacity(0.1),in:Circle());VStack(alignment:.leading,spacing:10){Text(title).font(.system(size:15,weight:.semibold));Text(detail).font(.system(size:11)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true);content()}.frame(maxWidth:.infinity,alignment:.leading)}.padding(17).background(Theme.panel,in:RoundedRectangle(cornerRadius:14))
    }
}
struct StartupRootView:View {
    @ObservedObject var store:LibraryStore
    var body:some View{Group{if store.startupChecking{SplashView()}else{LibraryView(store:store)}}}
}

struct MicrophoneControls:View {
    @ObservedObject var store:LibraryStore
    var body:some View{VStack(alignment:.leading,spacing:10){
        HStack{Circle().fill(store.microphonePermission == .allowed ? Theme.mint:Theme.muted).frame(width:6,height:6);Text("Microphone access: "+store.microphonePermission.rawValue).font(.system(size:12,weight:.medium))}
        HStack{
            if store.microphonePermission == .notRequested{Button("Enable microphone",action:store.requestMicrophone).buttonStyle(MintButton(secondary:true)).disabled(store.microphoneRequestPending)}
            Button("macOS Microphone settings",action:store.openMicrophoneSettings).buttonStyle(.plain).foregroundStyle(Theme.mint).font(.system(size:11))
            if store.microphoneRequestPending{ProgressView().controlSize(.small)}
        }
        Text("macOS controls this permission. Allow it only if you want games launched through Manker to use your microphone. Manker does not record or upload audio.").font(.system(size:10)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)
    }}
}
