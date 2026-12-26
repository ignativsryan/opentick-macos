import AppKit
import WebKit



final class Terminal: NSObject, NSApplicationDelegate, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var web: WKWebView!
    var port: UInt16 = 0
    let testing = CommandLine.arguments.contains("--self-test")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let high = UInt64.random(in: .min ... .max), low = UInt64.random(in: .min ... .max)
        port = opentick_start(high, low)
        guard port != 0 else { fail("Could not open a local paper session."); return }
        let key = String(format: "%016llx%016llx", high, low)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let bootstrap = "window.paperKey = '\(key)'; window.faults=[]; window.onerror=m=>faults.push(String(m)); window.onunhandledrejection=e=>faults.push(String(e.reason));"
        config.userContentController.addUserScript(WKUserScript(source:bootstrap, injectionTime:.atDocumentStart, forMainFrameOnly:true))
        web = WKWebView(frame:.zero, configuration:config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.underPageBackgroundColor = NSColor(calibratedRed:0.05, green:0.06, blue:0.08, alpha:1)
        let visible = NSScreen.main?.visibleFrame.size ?? NSSize(width:1400,height:900)
        let compact = CommandLine.arguments.contains("--compact")
        let size = testing ? (compact ? NSSize(width:930,height:600) : NSSize(width:1360,height:830)) : NSSize(width:min(1550,visible.width-40),height:min(1000,visible.height-72))
        window = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        window.title = "OpenTick  ·  Paper simulator"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named:.darkAqua)
        window.contentMinSize = NSSize(width:930,height:600)
        window.contentView = web
        window.delegate = self
        window.center()
        menus()
        if testing {
            window.alphaValue = 0
            window.orderBack(nil)
            DispatchQueue.main.asyncAfter(deadline:.now()+25) { self.fail("UI check timed out") }
        } else {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps:true)
        }
        web.load(URLRequest(url:URL(string:"http://127.0.0.1:\(port)/")!))
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }
    func windowDidResize(_ notification:Notification) {
        if web.pageZoom>1 { web.pageZoom=min(web.pageZoom,max(1,web.bounds.width/920)) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if testing || web == nil { return .terminateNow }
        let a = NSAlert()
        a.messageText = "End this paper session?"
        a.informativeText = "Quitting clears the simulated account, orders, alerts and drawings."
        a.addButton(withTitle:"Quit")
        a.addButton(withTitle:"Cancel")
        return a.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }
    func menus() {
        let bar = NSMenu()
        func add(_ title:String) -> NSMenu {
            let m = NSMenu(title:title)
            bar.addItem(withTitle:title,action:nil,keyEquivalent:"").submenu = m
            return m
        }
        let main = add("OpenTick")
        main.addItem(withTitle:"About OpenTick",action:#selector(showInfo),keyEquivalent:"").target = self
        main.addItem(.separator())
        main.addItem(withTitle:"Hide OpenTick",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        main.addItem(withTitle:"Quit OpenTick",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit = add("Edit")
        for (title,cmd,key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle:title,action:NSSelectorFromString(cmd),keyEquivalent:key)
        }
        let view = add("View")
        for (i,p) in [("Zoom In","="),("Zoom Out","-"),("Actual Size","0")].enumerated() {
            let item = view.addItem(withTitle:p.0, action:#selector(zoom(_:)),keyEquivalent:p.1)
            item.tag=i; item.target=self
        }
        let win = add("Window")
        win.addItem(withTitle:"Minimize",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        win.addItem(withTitle:"Close",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"w")
        win.addItem(withTitle:"Toggle Full Screen",action:#selector(NSWindow.toggleFullScreen(_:)),keyEquivalent:"f").keyEquivalentModifierMask=[.command,.control]
        NSApp.mainMenu=bar
    }
    @objc func zoom(_ sender:NSMenuItem) {
        web.pageZoom = sender.tag == 2 ? 1 : min(max(1,web.bounds.width/920),min(1.5,max(0.7,web.pageZoom + (sender.tag == 0 ? 0.1 : -0.1))))
    }
    @objc func showInfo() {
        let a=NSAlert()
        a.messageText="OpenTick for Mac · 1.0"
        a.informativeText="Apple Silicon port of OpenTick by RitOnchain (MIT). Generated prices and paper trades only. This separate simulator uses OpenTick’s virtual $100,000 account and 10× margin rules. Sessions clear when you quit. No wallet or Aurus connection."
        a.runModal()
    }
    func webView(_ webView:WKWebView, decidePolicyFor action:WKNavigationAction, decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
        guard let u=action.request.url, u.scheme=="http", u.host=="127.0.0.1",u.port==Int(port),action.targetFrame?.isMainFrame==true else {
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message:String, initiatedByFrame frame: WKFrameInfo,completionHandler:@escaping(Bool)->Void) {
        let a=NSAlert(); a.messageText=message
        a.addButton(withTitle:"Reset"); a.addButton(withTitle:"Cancel")
        completionHandler(a.runModal() == .alertFirstButtonReturn)
    }
    func webView(_ webView:WKWebView, runJavaScriptTextInputPanelWithPrompt prompt:String, defaultText:String?, initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping(String?)->Void) {
        let a=NSAlert(); a.messageText=prompt
        let txt=NSTextField(frame:NSRect(x:0,y:0,width:300,height:24))
        txt.stringValue=defaultText ?? ""; a.accessoryView=txt; a.window.initialFirstResponder=txt
        a.addButton(withTitle:"Save"); a.addButton(withTitle:"Cancel")
        completionHandler(a.runModal() == .alertFirstButtonReturn ? txt.stringValue : nil)
    }
    func fail(_ message:String) {
        if testing { fputs(message+"\n",stderr); exit(1) }
        let a=NSAlert(); a.messageText=message; a.runModal()
        exit(1)
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error) { fail(error.localizedDescription) }
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {
        if testing { verify(0) }
    }
    func verify(_ i:Int) {
        web.evaluateJavaScript("[document.body.dataset.ready||'',document.body.dataset.tick||'',document.getElementById('mode')?.textContent||'',faults.join('; ')]") { value,error in
            let state=value as? [String] ?? []
            if error != nil || i>42 || state.count != 4 || !state[3].isEmpty {
                self.fail("WebView: \(state) \(String(describing:error))"); return
            }
            if state[0] != "yes" || state[1].isEmpty || state[1]=="undefined" || state[2] != "PAPER · SIMULATED" {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.3) { self.verify(i+1) }; return
            }
            self.capture()
        }
    }
    func capture() {
        web.takeSnapshot(with:nil) { image,error in
            if let dest=ProcessInfo.processInfo.environment["OPENTICK_PREVIEW"], let bytes=image?.tiffRepresentation, let png=NSBitmapImageRep(data:bytes)?.representation(using:.png,properties:[:]) {
                do { try png.write(to:URL(fileURLWithPath:dest)) } catch { self.fail("Preview failed") }
            }
            self.probe()
        }
    }
    func probe() {
        let src = """
        const require=(x,m)=>{if(!x) throw new Error(m)};
        const submit=document.getElementById('tkSubmit');
        require(submit.getBoundingClientRect().right<=innerWidth+1,'clipped ticket');
        require(submit.getBoundingClientRect().bottom<=document.getElementById('ticket').getBoundingClientRect().bottom+1,'ticket too tall');
        const cv = document.getElementById('chart');
        const bytes=cv.getContext('2d').getImageData(0,0,cv.width,cv.height).data;
        let bright=0;
        for(let i=0;i<bytes.length;i+=16) if(bytes[i+1]>140) bright++;
        require(bright>250,'empty plot');
        require(document.getElementById('mode').getBoundingClientRect().right<=innerWidth+1,'clipped paper status');
        for(const name of ['ind','sym']){
          document.getElementById(name+'Btn').click();
          const box=document.getElementById(name+'Menu').getBoundingClientRect();
          require(box.width>0 && document.elementFromPoint(box.left+5,box.top+8).closest('#'+name+'Menu'),'menu clipped');
          document.body.click();
        }
        const be=new OT.RemoteBackend('',window.paperKey);
        require((await fetch('/api/account')).status===401,'anonymous');
        require((await fetch('/api/account/reset',{method:'POST',headers:{'X-OpenTick-Token':window.paperKey}})).status===403,'missing request guard');
        const series=await be.candles({symbol:3,tf:'15m',limit:100});
        require(series.candles.length===100,'history');
        const before=await be.account();
        require(before.positions.length===0,'fresh session');
        await be.placeOrder({symbol:3,side:'LONG',kind:'MARKET',qty:0.1});
        const pos=(await be.account()).positions[0];
        require(pos && pos.qty>0,'paper fill');
        await be.closePosition(pos.id);
        require((await be.account()).positions.length===0,'paper close');
        await be.resetAccount();
        await be.replayAction({symbol:3,action:'start',tf:'15m',index:10});
        require((await be.replay(3)).state!=='off','replay');
        await be.replayAction({symbol:3,action:'stop'});
        return 'PASS: native UI, price stream, depth, account, auth, request guard, candles, paper fill, close, reset, replay';
        """
        web.callAsyncJavaScript(src,arguments:[:],in:nil,in:.page) { result in
            switch result {
            case .success(let v): print(v); exit(0)
            case .failure(let e): self.fail(String(describing:e))
            }
        }
    }
}
let app=NSApplication.shared
let delegate=Terminal()
app.delegate=delegate
app.setActivationPolicy(delegate.testing ? .accessory : .regular)
app.run()
