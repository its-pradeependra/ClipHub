import Cocoa

class About {
  private let websiteURL = "https://kayease.com"
  private let email = "team@kayease.com"

  private var credits: NSMutableAttributedString {
    let labelColor = NSColor.labelColor
    let text = NSMutableAttributedString()

    // Tagline + description shown under the app name/icon in the standard About panel.
    let body = NSMutableAttributedString(
      string: """
      Copy once. Paste anything, anytime.

      ClipHub keeps a searchable history of everything you copy, so any snippet \
      or image you need is always one shortcut away. It lives quietly in your \
      menu bar, keeps every clip on your Mac, and never touches the internet.
      """,
      attributes: [.foregroundColor: labelColor]
    )
    text.append(body)
    text.append(NSAttributedString(string: "\n\n"))

    // Clickable links.
    let links = NSMutableAttributedString(
      string: "Website  •  Email",
      attributes: [.foregroundColor: labelColor]
    )
    let ns = links.string as NSString
    links.addAttribute(.link, value: websiteURL, range: ns.range(of: "Website"))
    links.addAttribute(.link, value: "mailto:\(email)", range: ns.range(of: "Email"))
    text.append(links)

    text.setAlignment(.center, range: NSRange(location: 0, length: text.length))
    return text
  }

  @objc
  func openAbout(_ sender: NSMenuItem?) {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [NSApplication.AboutPanelOptionKey.credits: credits])
  }
}
