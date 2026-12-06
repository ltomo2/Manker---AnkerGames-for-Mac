import AppKit
import SwiftUI

@MainActor final class AppDelegate:NSObject,NSApplicationDelegate,NSMenuDelegate {
    var window:NSWindow!
    var store:LibraryStore!
    var tray:NSStatusItem!
    func applicationDidFinishLaunching(_ notification:Notification) {
        let previewMode=Bundle.main.object(forInfoDictionaryKey:"MankerPreviewMode") as? String
        let previewSplash=previewMode=="splash" || CommandLine.arguments.contains("--preview-splash")
        let previewSetup=previewMode=="setup" || CommandLine.arguments.contains("--preview-setup")
        if previewSplash || previewSetup {
            let root=URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("Manker Screenshot Preview")
            store=LibraryStore(paths:AppPaths(bottle:root.appendingPathComponent("Bottles/Manker"),wine:root.appendingPathComponent("CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine"),support:root.appendingPathComponent("Support")))
            if previewSetup{store.downloadsOpen=false;store.connectionOpen=true;store.setupStatus="Start by installing CrossOver from CodeWeavers."}
        }else{store=LibraryStore()}
        let menu=NSMenu();let app=NSMenuItem();menu.addItem(app);let am=NSMenu();app.submenu=am
        am.addItem(item("About Manker",#selector(about)))
        am.addItem(item("Settings…",#selector(appSettings),key:","))
        am.addItem(.separator());am.addItem(item("Hide Manker",#selector(NSApplication.hide(_:)),key:"h",target:NSApp));am.addItem(item("Quit Manker",#selector(NSApplication.terminate(_:)),key:"q",target:NSApp))
        let file=NSMenuItem();menu.addItem(file);file.submenu=NSMenu(title:"File");file.submenu!.addItem(item("Add extracted game…",#selector(add),key:"o"));file.submenu!.addItem(item("Run Windows installer…",#selector(installer)));file.submenu!.addItem(item("Connection setup…",#selector(connection)));file.submenu!.addItem(item("Downloads & automation…",#selector(downloads)));file.submenu!.addItem(.separator());file.submenu!.addItem(item("Refresh library",#selector(refresh),key:"r"))
        let edit=NSMenuItem();menu.addItem(edit);edit.submenu=NSMenu(title:"Edit");for (title,action,key) in [("Cut",#selector(NSText.cut(_:)),"x"),("Copy",#selector(NSText.copy(_:)),"c"),("Paste",#selector(NSText.paste(_:)),"v"),("Select All",#selector(NSText.selectAll(_:)),"a")]{let i=NSMenuItem(title:title,action:action,keyEquivalent:key);edit.submenu!.addItem(i)}
        let game=NSMenuItem();menu.addItem(game);game.submenu=NSMenu(title:"Game");game.submenu!.addItem(item("Play selected game",#selector(play),key:"\r"));game.submenu!.addItem(item("Game settings…",#selector(settings)));game.submenu!.addItem(item("Find a game",#selector(find),key:"f"));game.submenu!.addItem(.separator());game.submenu!.addItem(item("Quit selected game",#selector(quitGame)));game.submenu!.addItem(item("Force Quit selected game…",#selector(forceGame)))
        let win=NSMenuItem();menu.addItem(win);win.submenu=NSMenu(title:"Window");win.submenu!.addItem(item("Minimise",#selector(minimise),key:"m"));win.submenu!.addItem(item("Compact window",#selector(compact),key:"0"));win.submenu!.addItem(item("Reset window size",#selector(resetSize)));win.submenu!.addItem(item("Show library",#selector(show)));NSApp.windowsMenu=win.submenu
        if previewMode != nil{file.submenu!.addItem(item("Save preview screenshot",#selector(savePreviewScreenshot)))}
        NSApp.mainMenu=menu
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1220,height:850),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.title="Manker";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isMovableByWindowBackground=true;window.backgroundColor=NSColor(red:12/255,green:17/255,blue:25/255,alpha:1);window.minSize=NSSize(width:980,height:710);window.center();window.contentView=NSHostingView(rootView:StartupRootView(store:store));window.setFrameAutosaveName("AnkerLibraryWindowV2")
        tray=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength);tray.button?.image=NSImage(systemSymbolName:"play.square",accessibilityDescription:"Manker");tray.menu=NSMenu();tray.menu?.delegate=self
        if previewSplash{window.contentView=NSHostingView(rootView:SplashView())}
        show()
    }
    func item(_ title:String,_ action:Selector,key:String="",target:AnyObject?=nil)->NSMenuItem {let i=NSMenuItem(title:title,action:action,keyEquivalent:key);i.target=target ?? self;return i}
    @objc func savePreviewScreenshot(){
        guard let mode=Bundle.main.object(forInfoDictionaryKey:"MankerPreviewMode") as? String,
              let view=(window.attachedSheet ?? window).contentView,
              let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) else{return}
        view.cacheDisplay(in:view.bounds,to:bitmap)
        guard let bytes=bitmap.representation(using:.png,properties:[:]) else{return}
        let folder=URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("Manker Screenshots")
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        try? bytes.write(to:folder.appendingPathComponent(mode+".png"),options:.atomic)
    }
    @objc func minimise(){window.performMiniaturize(nil)}
    @objc func compact(){window.setContentSize(NSSize(width:980,height:710))}
    @objc func resetSize(){window.setContentSize(NSSize(width:1220,height:850));window.center()}
    @objc func show(){window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)}
    @objc func add(){show();store.chooseFolder()}
    @objc func installer(){show();store.installer()}
    @objc func connection(){show();store.openConnection()}
    @objc func downloads(){show();store.downloadsOpen=true}
    @objc func refresh(){store.refresh()}
    @objc func play(){if let g=store.selected{store.play(g)}}
    @objc func settings(){show();if store.selected != nil{store.settingsOpen=true}}
    @objc func find(){show();NotificationCenter.default.post(name:.init("FocusLibrarySearch"),object:nil)}
    @objc func appSettings(){show();store.refreshMicrophonePermission();store.infoOpen=true}
    @objc func about(){show();store.infoOpen=true}
    @objc func quitGame(){if let g=store.selected{store.stop(g,force:false)}}
    @objc func forceGame(){show();if let g=store.selected{store.stop(g,force:true)}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
    func applicationDockMenu(_ sender:NSApplication)->NSMenu?{sessionMenu()}
    func menuNeedsUpdate(_ menu:NSMenu){menu.removeAllItems();for item in sessionMenu().items{sessionMenuDummy(item,menu)}}
    func sessionMenuDummy(_ item:NSMenuItem,_ menu:NSMenu){item.menu?.removeItem(item);menu.addItem(item)}
    func sessionMenu()->NSMenu {
        let m=NSMenu();m.addItem(item("Show library",#selector(show)));m.addItem(.separator())
        for g in store.games where store.running.contains(g.id){
            let sub=NSMenuItem(title:g.title+" · Running",action:nil,keyEquivalent:"");sub.submenu=NSMenu();let close=item("Quit game",#selector(stopFromMenu(_:)));close.representedObject=g.id;sub.submenu!.addItem(close);let force=item("Force Quit…",#selector(forceFromMenu(_:)));force.representedObject=g.id;sub.submenu!.addItem(force);m.addItem(sub)
        }
        if store.running.isEmpty{let idle=NSMenuItem(title:"No games running",action:nil,keyEquivalent:"");idle.isEnabled=false;m.addItem(idle)}
        m.addItem(.separator());m.addItem(item("Open Steam",#selector(steam)));return m
    }
    @objc func stopFromMenu(_ item:NSMenuItem){if let id=item.representedObject as? String,let g=store.games.first(where:{$0.id==id}){store.stop(g,force:false)}}
    @objc func forceFromMenu(_ item:NSMenuItem){show();if let id=item.representedObject as? String,let g=store.games.first(where:{$0.id==id}){store.stop(g,force:true)}}
    @objc func steam(){store.openSteam()}
}
@main struct Main {
    @MainActor static func main(){let app=NSApplication.shared;let delegate=AppDelegate();app.delegate=delegate;app.setActivationPolicy(.regular);withExtendedLifetime(delegate){app.run()}}
}
