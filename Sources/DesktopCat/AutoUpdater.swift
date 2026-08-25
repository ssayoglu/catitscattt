import Foundation
import AppKit

/// GitHub Releases üzerinden otomatik güncelleme kontrolü yapan sınıf.
final class AutoUpdater {
    static let shared = AutoUpdater()
    
    // GitHub repo adresi (Kullanıcı kendi reposunu buraya girmelidir)
    private let repoAPIURL = "https://api.github.com/repos/serkansayoglu/DesktopCat/releases/latest"
    
    func checkForUpdates(manual: Bool = false) {
        guard let url = URL(string: repoAPIURL) else { return }
        
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            guard let data = data, error == nil else {
                if manual { self.showAlert(title: "Hata", message: "Güncelleme sunucusuna bağlanılamadı.") }
                return
            }
            
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let latestVersionTag = json["tag_name"] as? String,
               let htmlUrl = json["html_url"] as? String {
                
                let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
                let latestVersion = latestVersionTag.replacingOccurrences(of: "v", with: "")
                
                if latestVersion > currentVersion {
                    DispatchQueue.main.async {
                        self.promptForUpdate(version: latestVersion, url: htmlUrl)
                    }
                } else if manual {
                    DispatchQueue.main.async {
                        self.showAlert(title: "Güncel", message: "Mevcut en son sürümü (v\(currentVersion)) kullanıyorsunuz.")
                    }
                }
            }
        }
        task.resume()
    }
    
    private func promptForUpdate(version: String, url: String) {
        let alert = NSAlert()
        alert.messageText = "Yeni Sürüm Mevcut! (v\(version))"
        alert.informativeText = "DesktopCat'in yeni bir sürümü yayınlandı. İndirme sayfasına gitmek ister misiniz?"
        alert.addButton(withTitle: "İndir")
        alert.addButton(withTitle: "İptal")
        
        if alert.runModal() == .alertFirstButtonReturn {
            if let downloadURL = URL(string: url) {
                NSWorkspace.shared.open(downloadURL)
            }
        }
    }
    
    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Tamam")
        alert.runModal()
    }
}
