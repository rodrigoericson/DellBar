import Cocoa
let ws = NSWorkspace.shared
let prefs = UserDefaults.standard
let accent = NSColor(srgbRed:0.025, green:0.30, blue:0.68, alpha:1)
let home = FileManager.default.homeDirectoryForCurrentUser
let barHeight: CGFloat = 42
struct RunningIndicatorStyle: Equatable {
    let diameter: CGFloat
    let isActive: Bool
    let glowRadius: CGFloat
}
enum RunningIndicatorPolicy {
    static let layerName = "runningIndicator"
    static func style(running: Bool, selected: Bool) -> RunningIndicatorStyle? {
        guard running else { return nil }
        return selected
            ? RunningIndicatorStyle(diameter: 7, isActive: true, glowRadius: 4)
            : RunningIndicatorStyle(diameter: 5, isActive: false, glowRadius: 1.5)
    }
    static func frame(for style: RunningIndicatorStyle, width: CGFloat) -> CGRect {
        CGRect(x: width - style.diameter - 3, y: 27, width: style.diameter, height: style.diameter)
    }
}
class Tile:NSButton {
    var run:()->Void = {}
    var hover = false { didSet { needsDisplay = true } }
    init(_ x:CGFloat,_ width:CGFloat,_ name:String,_ icon:NSImage?,_ selected:Bool = false,_ running:Bool = false,_ action:@escaping ()->Void) {
        super.init(frame:NSRect(x:x,y:3,width:width,height:36))
        isBordered=false; wantsLayer=true; layer?.cornerRadius=7
        image=icon; imagePosition=icon == nil ? .noImage : .imageOnly
        title=icon == nil ? name : ""; toolTip=name; setAccessibilityLabel(name)
        font = .systemFont(ofSize:13,weight:.medium); contentTintColor = .labelColor
        target=self; self.action=#selector(fire); run=action
        if selected { layer?.backgroundColor=accent.withAlphaComponent(0.14).cgColor }
        applyRunningIndicator(running: running, selected: selected, width: width)
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited],owner:self))
    }
    func applyRunningIndicator(running: Bool, selected: Bool, width: CGFloat) {
        layer?.sublayers?.removeAll { $0.name == RunningIndicatorPolicy.layerName }
        guard let style = RunningIndicatorPolicy.style(running: running, selected: selected) else { return }
        let dot = CALayer()
        dot.name = RunningIndicatorPolicy.layerName
        dot.frame = RunningIndicatorPolicy.frame(for: style, width: width)
        dot.cornerRadius = style.diameter / 2
        dot.backgroundColor = NSColor.systemRed.cgColor
        dot.borderWidth = style.isActive ? 0.8 : 0.6
        dot.borderColor = NSColor.white.withAlphaComponent(style.isActive ? 0.9 : 0.7).cgColor
        dot.shadowColor = NSColor.systemRed.cgColor
        dot.shadowOpacity = style.isActive ? 0.95 : 0.55
        dot.shadowRadius = style.glowRadius
        dot.shadowOffset = .zero
        layer?.addSublayer(dot)
    }
    required init?(coder:NSCoder){ fatalError() }
    @objc func fire(){run()}
    override func mouseEntered(with event:NSEvent){hover=true}
    override func mouseExited(with event:NSEvent){hover=false}
    override func draw(_ rect:NSRect){
        if hover || isHighlighted {accent.withAlphaComponent(0.09).setFill();bounds.fill()}
        super.draw(rect)
    }
}
final class LauncherTile: Tile {
    override func draw(_ rect:NSRect) {
        if hover || isHighlighted {
            let shape=NSBezierPath(roundedRect:bounds.insetBy(dx:3,dy:1),xRadius:11,yRadius:11)
            let top=NSColor.white.withAlphaComponent(0.46)
            let base=NSColor.white.withAlphaComponent(0.09)
            NSGradient(starting:top,ending:base)?.draw(in:shape,angle:isFlipped ? 90 : -90)
            NSColor.black.withAlphaComponent(isHighlighted ? 0.14 : 0.055).setFill()
            shape.fill()
            NSColor.white.withAlphaComponent(0.58).setStroke()
            shape.lineWidth=1
            shape.stroke()
        }
        let ink=NSColor(srgbRed:0.17,green:0.18,blue:0.21,alpha:1)
        for row in 0..<3 {
            for col in 0..<3 {
                let box=NSRect(x:bounds.midX-10+CGFloat(col*8),y:bounds.midY-10+CGFloat(row*8),width:5,height:5)
                let square=NSBezierPath(roundedRect:box,xRadius:1.5,yRadius:1.5)
                NSColor.white.withAlphaComponent(0.35).setStroke()
                square.lineWidth=1
                square.stroke()
                ink.setFill()
                square.fill()
            }
        }
    }
}
func glass(_ content:NSView, radius:CGFloat)->NSView {
    let root=NSView(frame:content.bounds)
    root.wantsLayer=true
    root.layer?.cornerRadius=radius
    root.layer?.cornerCurve = .continuous
    root.layer?.masksToBounds=true
    let menu = radius > 0
    let reduced = ws.accessibilityDisplayShouldReduceTransparency
    if reduced {
        root.layer?.backgroundColor=NSColor.windowBackgroundColor.cgColor
    } else {
        // Sample other windows independently of the glass and the controls.
        let blur=NSVisualEffectView(frame:root.bounds)
        blur.blendingMode = .behindWindow
        blur.material = .underWindowBackground
        blur.state = .active
        blur.alphaValue = menu ? 0.58 : 0.20
        blur.autoresizingMask=[.width,.height]
        root.addSubview(blur)
        let g=NSGlassEffectView(frame:root.bounds)
        g.cornerRadius=radius
        g.style = .clear
        g.alphaValue = menu ? 0.55 : 0.35
        g.autoresizingMask=[.width,.height]
        root.addSubview(g)
        content.wantsLayer=true
        content.layer?.backgroundColor=NSColor.white.withAlphaComponent(menu ? 0.30 : 0.09).cgColor
        root.layer?.borderColor=NSColor.white.withAlphaComponent(0.48).cgColor
        root.layer?.borderWidth=0.8
    }
    content.autoresizingMask=[.width,.height]
    root.addSubview(content)
    return root
}
final class FinderRow: Tile {
    override func draw(_ rect:NSRect) {
        let active = hover || isHighlighted
        layer?.backgroundColor = active ? NSColor.controlAccentColor.withAlphaComponent(0.10).cgColor : nil
        let color = active ? NSColor.controlAccentColor : NSColor.labelColor
        if let image {
            let icon = image.copy() as! NSImage
            icon.isTemplate = true
            let scale=min(19/icon.size.width,18/icon.size.height)
            let size=NSSize(width:icon.size.width*scale,height:icon.size.height*scale)
            let r=NSRect(x:round(19-size.width/2),y:round((bounds.height-size.height)/2),width:size.width,height:size.height)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo:nil)
            icon.draw(in:r)
            color.setFill();r.fill(using:.sourceAtop)
            NSGraphicsContext.current?.cgContext.endTransparencyLayer()
            NSGraphicsContext.restoreGraphicsState()
        }
        let style=NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        (toolTip ?? "").draw(in:NSRect(x:37,y:round((bounds.height-17)/2),width:bounds.width-44,height:18),
            withAttributes:[.font:NSFont.systemFont(ofSize:13),.foregroundColor:color,.paragraphStyle:style])
    }
}
class TopDown:NSView { override var isFlipped:Bool {true} }
class Launcher:NSPanel,NSSearchFieldDelegate {
    override var canBecomeKey:Bool {true}
    weak var owner:Controller?
    let field=NSSearchField(frame:NSRect(x:18,y:478,width:384,height:32))
    let scroll=NSScrollView()
    let list=TopDown()
    let heading=NSTextField(labelWithString:"")
    let recentView=NSView(frame:NSRect(x:14,y:355,width:392,height:114))
    var apps=[CatalogEntry](),matches=[CatalogEntry](),rows=[Tile]()
    var selected=0
    var outside:Any?
    func name(_ url:URL)->String {
        let s=FileManager.default.displayName(atPath:url.path)
        return s.hasSuffix(".app") ? String(s.dropLast(4)) : s
    }
    func label(_ title:String,_ x:CGFloat,_ y:CGFloat)->NSTextField {
        let l=NSTextField(labelWithString:title)
        l.font = .systemFont(ofSize:13,weight:.semibold)
        l.frame=NSRect(x:x,y:y,width:350,height:19)
        return l
    }
    let places=NSScrollView(frame:NSRect(x:0,y:10,width:222,height:508))
    func reloadPlaces(){
        let doc=TopDown(frame:NSRect(x:0,y:0,width:places.contentSize.width,height:508))
        var y:CGFloat=1
        func group(_ title:String){
            y+=10
            let l=label(title,19,y)
            l.frame.size.width=180
            l.textColor = .secondaryLabelColor
            l.font = .systemFont(ofSize:11,weight:.semibold)
            doc.addSubview(l);y+=20
        }
        func row(_ title:String,_ symbol:String,_ url:URL){
            let icon=NSImage(systemSymbolName:symbol,accessibilityDescription:nil) ?? NSImage(systemSymbolName:"folder",accessibilityDescription:nil)
            let b=FinderRow(10,doc.frame.width-20,title,icon){[weak self] in self?.openURL(url)}
            b.frame=NSRect(x:10,y:y,width:doc.frame.width-20,height:31)
            doc.addSubview(b);y+=32
        }
        let finder=URL(fileURLWithPath:"/System/Library/CoreServices/Finder.app/Contents")
        func shortcut(_ name:String)->URL {finder.appendingPathComponent("Applications/"+name+".app")}
        row("Recentes","clock",shortcut("Recents"))
        row("Compartilhado","folder.badge.person.crop",finder.appendingPathComponent("Resources/MyLibraries/SharedDocuments.cannedSearch/Resources/search.savedSearch"))
        group("Favoritos")
        row("Aplicativos","appstore",URL(fileURLWithPath:"/Applications"))
        row("Mesa","menubar.dock.rectangle",home.appendingPathComponent("Desktop"))
        row("Documentos","doc",home.appendingPathComponent("Documents"))
        row("Downloads","arrow.down.circle",home.appendingPathComponent("Downloads"))
        row("Imagens","photo",home.appendingPathComponent("Pictures"))
        group("Localizações")
        row("iCloud Drive","icloud",shortcut("iCloud Drive"))
        row(NSUserName(),"house",home)
        let fm=FileManager.default
        let root=URL(fileURLWithPath:"/")
        row(fm.displayName(atPath:"/"),"internaldrive",root)
        let keys:Set<URLResourceKey>=[.volumeIsInternalKey,.volumeLocalizedNameKey]
        let volumes=fm.mountedVolumeURLs(includingResourceValuesForKeys:Array(keys),options:.skipHiddenVolumes) ?? []
        for u in volumes.filter({$0.path.hasPrefix("/Volumes/") && $0.resolvingSymlinksInPath().path != "/"}).sorted(by:{$0.path.localizedStandardCompare($1.path) == .orderedAscending}){
            let info=try? u.resourceValues(forKeys:keys)
            row(info?.volumeLocalizedName ?? u.lastPathComponent,info?.volumeIsInternal == true ? "internaldrive":"externaldrive",u)
        }
        row("AirDrop","airplayaudio",shortcut("AirDrop"))
        row("Lixo","trash",home.appendingPathComponent(".Trash"))
        doc.frame.size.height=max(y+3,places.contentSize.height)
        places.documentView=doc
        doc.scroll(.zero)
    }
    init(_ controller:Controller){
        owner=controller
        super.init(contentRect:NSRect(x:0,y:0,width:642,height:528),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;isOpaque=false;backgroundColor = .clear
        level = .popUpMenu;hasShadow=true;hidesOnDeactivate=false
        appearance=NSAppearance(named:.aqua)
        collectionBehavior=[.canJoinAllSpaces,.ignoresCycle]
        let shell=NSView(frame:NSRect(origin:.zero,size:frame.size))
        contentView=glass(shell,radius:24)
        let tint=NSView(frame:NSRect(x:0,y:0,width:222,height:528))
        tint.wantsLayer=true;tint.layer?.backgroundColor=NSColor.white.withAlphaComponent(0.21).cgColor
        shell.addSubview(tint)
        places.drawsBackground=false;places.hasVerticalScroller=true;places.autohidesScrollers=true
        places.scrollerStyle = .overlay
        shell.addSubview(places)
        let line=NSBox(frame:NSRect(x:221,y:12,width:1,height:504))
        line.boxType = .separator;shell.addSubview(line)
        let body=NSView(frame:NSRect(x:222,y:0,width:420,height:528))
        shell.addSubview(body)
        field.controlSize = .large;field.font = .systemFont(ofSize:15)
        field.placeholderString="Pesquisar aplicativos"; field.delegate=self
        field.sendsSearchStringImmediately=false
        body.addSubview(field);body.addSubview(recentView)
        heading.font = .systemFont(ofSize:13,weight:.semibold)
        body.addSubview(heading)
        scroll.drawsBackground=false;scroll.hasVerticalScroller=true;scroll.autohidesScrollers=true
        scroll.scrollerStyle = .overlay;scroll.documentView=list;body.addSubview(scroll)
        let sep=NSBox(frame:NSRect(x:18,y:51,width:384,height:1));sep.boxType = .separator;body.addSubview(sep)
        let settings=Tile(14,130,"Ajustes",NSImage(systemSymbolName:"gearshape",accessibilityDescription:nil)){[weak self] in
            self?.openURL(URL(fileURLWithPath:"/System/Applications/System Settings.app"))
        }
        settings.imagePosition = .imageLeft;settings.title="  Ajustes";settings.alignment = .left
        settings.frame.origin.y=8;body.addSubview(settings)
        let moreButton=Tile(316,90,"Mais  •••",nil){[weak self] in self?.more()}
        moreButton.frame.origin.y=8;body.addSubview(moreButton)
    }
    func more(){
        guard let owner,let view=contentView else{return}
        let m=NSMenu()
        m.addItem(owner.item(prefs.bool(forKey:"single") ? "Mostrar nas duas telas":"Mostrar só na principal",#selector(Controller.toggle)))
        if !owner.shortcut.active && !prefs.bool(forKey:"disableCommandTap") {
            m.addItem(owner.item("Permitir monitoramento de entrada…",#selector(Controller.permission)))
        }
        let key = owner.shortcut.target
        let verb = prefs.bool(forKey:"disableCommandTap") ? "Ativar" : "Desativar"
        m.addItem(owner.item(verb + " atalho " + key.title, #selector(Controller.toggleShortcut)))
        m.addItem(owner.item("Usar " + key.opposite.title + " para iniciar", #selector(Controller.switchKey)))
        m.addItem(owner.item("Limpar recentes",#selector(Controller.clearRecent)))
        m.addItem(.separator());m.addItem(owner.item("Sair da DellBar",#selector(Controller.quit)))
        m.popUp(positioning:nil,at:NSPoint(x:477,y:50),in:view)
        dismiss()
    }
    func dismiss(){
        if let outside { NSEvent.removeMonitor(outside);self.outside=nil }
        orderOut(nil)
    }
    override func cancelOperation(_ sender:Any?){dismiss()}
    override func resignKey(){super.resignKey();if isVisible {dismiss()}}
    func openURL(_ url:URL){dismiss();ws.open(url)}
    func show(_ anchor:NSView){
        guard let bar=anchor.window,let owner else{return}
        owner.windowPreview.dismiss()
        if isVisible && screen==bar.screen {dismiss();return}
        dismiss()
        setFrameOrigin(NSPoint(x:bar.frame.minX+10,y:bar.frame.maxY+9))
        reloadPlaces()
        field.stringValue=""
        apps=owner.catalog.mergedEntries(recent: owner.recent())
        recentView.subviews=[]
        let last=owner.recent().prefix(5)
        recentView.addSubview(label("Recentes",8,86))
        if last.isEmpty {recentView.addSubview(label("Os apps que você usar aparecerão aqui.",8,43))}
        for (i,url) in last.enumerated(){
            let x=CGFloat(i)*78
            let b=Tile(x,77,name(url),owner.icon(url,36)){[weak self] in self?.openURL(url)}
            b.frame=NSRect(x:x,y:4,width:77,height:76)
            b.imagePosition = .imageAbove;b.title=name(url);b.font = .systemFont(ofSize:11,weight:.medium)
            b.cell?.lineBreakMode = .byTruncatingTail
            recentView.addSubview(b)
        }
        filter();makeKeyAndOrderFront(nil);makeFirstResponder(field)
        outside=NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]){[weak self] _ in self?.dismiss()}
    }
    func controlTextDidChange(_ obj:Notification){filter()}
    func filter(){
        let q=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        recentView.isHidden = !q.isEmpty
        matches=AppCatalogSearch.ranked(apps, query: q)
        let y:CGFloat=q.isEmpty ? 332:444
        heading.frame=NSRect(x:22,y:y,width:378,height:20)
        heading.stringValue=q.isEmpty ? "Todos os aplicativos" : (matches.isEmpty ? "Nenhum aplicativo encontrado" : "Resultados")
        scroll.frame=NSRect(x:14,y:57,width:392,height:y-62)
        rows=[];list.subviews=[];selected=0
        list.frame=NSRect(x:0,y:0,width:scroll.contentSize.width,height:max(scroll.contentSize.height,CGFloat(matches.count)*40))
        for (i,entry) in matches.enumerated(){
            let b=Tile(0,list.frame.width-5,entry.name,owner?.icon(entry.url,26)){[weak self] in self?.openURL(entry.url)}
            b.frame.origin.y=CGFloat(i)*40+2;b.frame.origin.x=3
            b.imagePosition = .imageLeft;b.title="  "+entry.name;b.alignment = .left
            b.contentTintColor = .labelColor;b.cell?.lineBreakMode = .byTruncatingTail
            list.addSubview(b);rows.append(b)
        }
        list.scroll(.zero);highlight()
    }
    func highlight(){
        for (i,b) in rows.enumerated(){b.layer?.backgroundColor = i==selected ? accent.withAlphaComponent(0.19).cgColor : nil}
        if rows.indices.contains(selected){list.scrollToVisible(rows[selected].frame)}
    }
    @objc func enter(){if matches.indices.contains(selected){openURL(matches[selected].url)}}
    func control(_ control:NSControl,textView:NSTextView,doCommandBy cmd:Selector)->Bool {
        switch cmd {
        case #selector(NSResponder.moveUp(_:)):selected=max(0,selected-1)
        case #selector(NSResponder.moveDown(_:)):selected=min(max(0,matches.count-1),selected+1)
        case #selector(NSResponder.insertNewline(_:)):enter();return true
        case #selector(NSResponder.cancelOperation(_:)):dismiss();return true
        default:return false
        }
        highlight();return true
    }
}
final class PreviewCard: NSButton {
    var run: () -> Void = {}
    var hover = false { didSet { needsDisplay = true } }
    private let thumbView = NSImageView()
    private let placeholderView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    init(frame: NSRect, title: String, icon: NSImage, dimmed: Bool, action: @escaping () -> Void) {
        super.init(frame: frame)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 12
        self.title = ""
        toolTip = title
        setAccessibilityLabel(title)
        target = self
        self.action = #selector(fire)
        run = action

        let thumbFrame = NSRect(x: 8, y: 32, width: frame.width - 16, height: frame.height - 40)
        let backdrop = NSView(frame: thumbFrame)
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 8
        backdrop.layer?.masksToBounds = true
        backdrop.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.06).cgColor
        backdrop.alphaValue = dimmed ? 0.72 : 1.0
        addSubview(backdrop)

        thumbView.frame = backdrop.bounds
        thumbView.imageScaling = .scaleProportionallyUpOrDown
        thumbView.imageAlignment = .alignCenter
        backdrop.addSubview(thumbView)

        let iconSize: CGFloat = 40
        placeholderView.frame = NSRect(
            x: round((backdrop.bounds.width - iconSize) / 2),
            y: round((backdrop.bounds.height - iconSize) / 2),
            width: iconSize,
            height: iconSize
        )
        placeholderView.image = icon
        placeholderView.imageScaling = .scaleProportionallyUpOrDown
        backdrop.addSubview(placeholderView)

        titleLabel.frame = NSRect(x: 10, y: 8, width: frame.width - 20, height: 18)
        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        titleLabel.textColor = dimmed ? .secondaryLabelColor : .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.alignment = .center
        addSubview(titleLabel)

        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseEnteredAndExited], owner: self))
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? {
        let localPoint = convert(point, from: superview)
        return WindowPreviewInteraction.cardHitTest(point: localPoint, bounds: bounds) ? self : nil
    }
    override func mouseDown(with event: NSEvent) {
        run()
    }
    @objc func fire() { run() }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }

    func setThumbnail(_ image: NSImage) {
        thumbView.image = image
        placeholderView.isHidden = true
    }

    override func draw(_ rect: NSRect) {
        let active = hover || isHighlighted
        layer?.backgroundColor = active ? accent.withAlphaComponent(0.12).cgColor : NSColor.white.withAlphaComponent(0.16).cgColor
        super.draw(rect)
    }
}

final class WindowPreviewPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    weak var owner: Controller?
    private(set) var activePID: pid_t?
    private var requestID = 0
    private var outside: Any?
    private var cards: [CGWindowID: PreviewCard] = [:]

    init(_ controller: Controller) {
        owner = controller
        super.init(contentRect: NSRect(x: 0, y: 0, width: 480, height: 220), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        level = .popUpMenu
        hasShadow = true
        hidesOnDeactivate = false
        appearance = NSAppearance(named: .aqua)
        collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
    }

    func dismiss() {
        WindowPreviewDiagnostics.log("panel dismiss visible=\(isVisible) pid=\(activePID.map(String.init) ?? "-")")
        requestID += 1
        activePID = nil
        cards.removeAll()
        if let outside {
            NSEvent.removeMonitor(outside)
            self.outside = nil
        }
        orderOut(nil)
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }
    override func resignKey() {
        super.resignKey()
    }

    @objc private func requestPermission() {
        _ = WindowSystemBridge.requestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            ws.open(url)
        }
        dismiss()
    }

    func show(app: NSRunningApplication, icon: NSImage, anchor: NSRect, windows: [WindowSnapshot]) {
        dismiss()
        activePID = app.processIdentifier
        requestID += 1
        let currentRequest = requestID

        let cardWidth: CGFloat = 236
        let cardHeight: CGFloat = 176
        let gap: CGFloat = 10
        let padding: CGFloat = 12
        let headerHeight: CGFloat = 30
        let contentWidth = CGFloat(windows.count) * cardWidth + CGFloat(max(0, windows.count - 1)) * gap
        let screenFrame = NSScreen.screens.first(where: { $0.frame.intersects(anchor) })?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let maxPanelWidth = max(cardWidth + padding * 2, screenFrame.width - 24)
        let panelWidth = min(maxPanelWidth, contentWidth + padding * 2)
        let panelHeight = headerHeight + cardHeight + padding * 2

        let originX = min(max(screenFrame.minX + 12, anchor.midX - panelWidth / 2), screenFrame.maxX - panelWidth - 12)
        let originY = anchor.maxY + 9
        setFrame(NSRect(x: originX, y: originY, width: panelWidth, height: panelHeight), display: false)

        let shell = NSView(frame: NSRect(origin: .zero, size: frame.size))
        let header = NSTextField(labelWithString: "\(app.localizedName ?? "Aplicativo") (\(windows.count))")
        header.font = .systemFont(ofSize: 12, weight: .semibold)
        header.textColor = .labelColor
        header.frame = NSRect(x: padding + 2, y: panelHeight - headerHeight - 2, width: panelWidth - 170, height: 18)
        shell.addSubview(header)

        if !WindowSystemBridge.hasScreenCaptureAccess() {
            let allow = Tile(panelWidth - 152, 140, "Permitir miniaturas…", nil) { [weak self] in
                self?.requestPermission()
            }
            allow.frame = NSRect(x: panelWidth - 152, y: panelHeight - headerHeight - 6, width: 140, height: 24)
            allow.font = .systemFont(ofSize: 11, weight: .medium)
            shell.addSubview(allow)
        }

        let scroll = NSScrollView(frame: NSRect(x: padding, y: padding, width: panelWidth - padding * 2, height: cardHeight))
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = contentWidth > scroll.frame.width
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay

        let doc = NSView(frame: NSRect(x: 0, y: 0, width: max(scroll.frame.width, contentWidth), height: cardHeight))
        for (index, snapshot) in windows.enumerated() {
            let x = CGFloat(index) * (cardWidth + gap)
            let card = PreviewCard(
                frame: NSRect(x: x, y: 0, width: cardWidth, height: cardHeight),
                title: snapshot.title,
                icon: icon,
                dimmed: !snapshot.isOnScreen
            ) { [weak self] in
                let focused = WindowSystemBridge.focus(snapshot, app: app)
                WindowPreviewDiagnostics.log("card click id=\(snapshot.windowID) title=\(snapshot.title) focused=\(focused)")
                if WindowPreviewPolicy.shouldDismissAfterFocus(focused) {
                    self?.dismiss()
                }
            }
            doc.addSubview(card)
            cards[snapshot.windowID] = card
        }
        scroll.documentView = doc
        shell.addSubview(scroll)
        contentView = glass(shell, radius: 18)

        WindowPreviewDiagnostics.log("panel show frame=\(frame) screen=\(screenFrame) windows=\(windows.count)")
        makeKeyAndOrderFront(nil)
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            WindowPreviewDiagnostics.log("panel dismiss cause=globalMouseDown")
            self?.dismiss()
        }

        WindowSystemBridge.captureThumbnails(for: windows, maxSize: CGSize(width: 220, height: 136)) { [weak self] images in
            guard let self, self.requestID == currentRequest else { return }
            for (windowID, image) in images {
                self.cards[windowID]?.setThumbnail(image)
            }
        }
    }
}
class Controller:NSObject,NSApplicationDelegate {
    let shortcut=Shortcut()
    let catalog=AppCatalog(
        roots:["/Applications","/System/Applications","/System/Applications/Utilities",home.path+"/Applications"].map{URL(fileURLWithPath:$0)},
        extraApps:[URL(fileURLWithPath:"/System/Library/CoreServices/Finder.app")]
    )
    @objc func permission(){
        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {ws.open(url)}
    }
    @objc func switchKey(){shortcut.switchKey()}
    @objc func toggleShortcut(){
        let disable = !prefs.bool(forKey:"disableCommandTap")
        prefs.set(disable,forKey:"disableCommandTap")
        if disable {shortcut.stop()} else {shortcut.enable()}
    }
    func showFromKeyboard(){
        if launcher.isVisible {launcher.dismiss();return}
        let point=NSEvent.mouseLocation
        let panel=panels.first{ $0.screen?.frame.contains(point) == true } ?? panels.first
        if let view=panel?.contentView {launcher.show(view)}
    }
    lazy var launcher=Launcher(self)
    lazy var windowPreview=WindowPreviewPanel(self)
    @objc func clearRecent(){ prefs.set([String](),forKey:"recentApps") }
    func recent()->[URL]{
        (prefs.stringArray(forKey:"recentApps") ?? []).filter{FileManager.default.fileExists(atPath:$0)}.map{URL(fileURLWithPath:$0)}
    }
    @objc func activated(_ n:Notification){
        if let a=n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { remember(a) }
    }
    func remember(_ app:NSRunningApplication){
        guard app.activationPolicy == .regular,let u=app.bundleURL,u.pathExtension=="app",app.bundleIdentifier != Bundle.main.bundleIdentifier else{return}
        let prev=prefs.stringArray(forKey:"recentApps") ?? []
        if prev.first != u.path {prefs.set([u.path]+prev.filter{$0 != u.path}.prefix(4),forKey:"recentApps")}
    }
    var panels=[NSPanel]()
    var pins:[String] {
        get { prefs.stringArray(forKey:"pins") ?? ["/System/Library/CoreServices/Finder.app","/Applications/Opera.app","/Applications/WhatsApp.app","/Applications/Visual Studio Code.app","/Applications/ChatGPT.app"] }
        set { prefs.set(newValue,forKey:"pins") }
    }
    func applicationDidFinishLaunching(_ n:Notification){
        ws.notificationCenter.addObserver(self,selector:#selector(activated),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        if let a=ws.frontmostApplication {remember(a)}
        shortcut.start { [weak self] in self?.showFromKeyboard() }
        for event in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification] {
            ws.notificationCenter.addObserver(self,selector:#selector(invalidateCatalog),name:event,object:nil)
        }
        for event in [NSWorkspace.didLaunchApplicationNotification,NSWorkspace.didTerminateApplicationNotification,NSWorkspace.didActivateApplicationNotification,NSWorkspace.activeSpaceDidChangeNotification] {
            ws.notificationCenter.addObserver(self,selector:#selector(refresh),name:event,object:nil)
        }
        ws.notificationCenter.addObserver(self,selector:#selector(dismissPreview),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(dismissPreview),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        refresh()
        Timer.scheduledTimer(withTimeInterval:2,repeats:true){[weak self] _ in
            guard let self else{return}
            if self.panels.map({$0.frame}) != self.frames() {self.refresh()}
        }
    }
    func frames()->[NSRect]{
        NSScreen.screens.prefix(prefs.bool(forKey:"single") ? 1 : NSScreen.screens.count).map{
            NSRect(x:$0.frame.minX,y:$0.visibleFrame.minY,width:$0.frame.width,height:barHeight)
        }
    }
    func icon(_ u:URL,_ size:CGFloat)->NSImage{
        let i=ws.icon(forFile:u.path);i.size=NSSize(width:size,height:size);return i
    }
    @objc func dismissPreview(){windowPreview.dismiss()}
    func launch(_ u:URL,from anchor:NSView? = nil){
        WindowPreviewDiagnostics.log("launch path=\(u.path) anchor=\(anchor != nil) bar=\(anchor?.window != nil)")
        if let a=ws.runningApplications.first(where:{$0.bundleURL?.path == u.path}),a.activationPolicy == .regular {
            let windows=WindowSystemBridge.windows(for: a)
            WindowPreviewDiagnostics.log("launch app pid=\(a.processIdentifier) active=\(a.isActive) windows=\(windows.count)")
            if WindowPreviewPolicy.shouldShowPreview(windowCount: windows.count),let anchor,let bar=anchor.window {
                if windowPreview.isVisible && windowPreview.activePID == a.processIdentifier {
                    windowPreview.dismiss()
                    return
                }
                launcher.dismiss()
                let rect=bar.convertToScreen(anchor.frame)
                WindowPreviewDiagnostics.log("preview show pid=\(a.processIdentifier) anchor=\(rect) windows=\(windows.count)")
                windowPreview.show(app:a,icon:icon(u,36),anchor:rect,windows:windows)
                return
            }
            windowPreview.dismiss()
            WindowPreviewDiagnostics.log("preview dismiss fallback active=\(a.isActive)")
            if a.isActive {a.hide();return}
        } else {
            windowPreview.dismiss()
        }
        ws.open(u)
    }
    func item(_ name:String,_ action:Selector,_ u:URL?=nil)->NSMenuItem{
        let m=NSMenuItem(title:name,action:action,keyEquivalent:"");m.target=self;m.representedObject=u
        if let u {m.image=icon(u,18)};return m
    }
    @objc func openApp(_ m:NSMenuItem){if let u=m.representedObject as? URL {ws.open(u)}}
    @objc func pin(_ m:NSMenuItem){
        guard let path=(m.representedObject as? URL)?.path else{return}
        pins=pins.contains(path) ? pins.filter{$0 != path} : pins+[path]; refresh()
    }
    @objc func toggle(){prefs.set(!prefs.bool(forKey:"single"),forKey:"single");refresh()}
    @objc func quit(){NSApp.terminate(nil)}
    func menu(_ v:NSView){launcher.show(v)}
    @objc func invalidateCatalog(){catalog.invalidate()}
    @objc func refresh(){
        let running=ws.runningApplications.filter{$0.activationPolicy == .regular}
        var urls=pins.filter{FileManager.default.fileExists(atPath:$0)}.map{URL(fileURLWithPath:$0)}
        for a in running {if let u=a.bundleURL,!urls.contains(where:{$0.path==u.path}){urls.append(u)}}
        let layouts=frames()
        while panels.count>layouts.count {panels.removeLast().orderOut(nil)}
        for (index,f) in layouts.enumerated(){
            if index==panels.count {
                let p=NSPanel(contentRect:f,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
                p.isFloatingPanel=true;p.hidesOnDeactivate=false;p.level = .floating;p.hasShadow=false
                p.collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle];p.appearance=NSAppearance(named:.aqua)
                panels.append(p)
            }
            let p=panels[index];p.setFrame(f,display:true)
            p.isOpaque=false;p.backgroundColor = .clear
            let v=NSView(frame:NSRect(origin:.zero,size:f.size));p.contentView=glass(v,radius:0)
            let start=LauncherTile(6,44,"Aplicativos",nil){[weak self,weak v] in if let v {self?.menu(v)}}
            start.title=""
            start.setAccessibilityLabel("Aplicativos")
            v.addSubview(start)
            let divider=NSBox(frame:NSRect(x:54,y:10,width:1,height:22));divider.boxType = .separator;v.addSubview(divider)
            let w=min(46,(f.width-69)/CGFloat(max(1,urls.count)))
            for (i,u) in urls.enumerated(){
                let a=running.first{$0.bundleURL?.path==u.path}
                let t=Tile(63+CGFloat(i)*w,w-3,a?.localizedName ?? u.deletingPathExtension().lastPathComponent,icon(u,min(29,w-4)),a?.isActive ?? false,a != nil){[weak self] in self?.launch(u)}
                t.run={[weak self,weak t] in self?.launch(u,from:t)}
                let m=NSMenu();m.addItem(item(pins.contains(u.path) ? "Desafixar" : "Fixar na barra",#selector(pin),u));t.menu=m;v.addSubview(t)
            }
            p.orderFrontRegardless()
        }
    }
}
let app=NSApplication.shared
let controller=Controller()
app.delegate=controller
app.setActivationPolicy(.accessory)
app.run()
