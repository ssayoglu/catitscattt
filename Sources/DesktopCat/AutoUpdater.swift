import Foundation
import AppKit

/// GitHub `main` dalındaki her yeni commit'i otomatik algılayıp arka planda indirip derleyen
/// ve uygulamayı sessizce güncelleyip yeniden başlatan otomatik güncelleyici.
final class AutoUpdater {
    static let shared = AutoUpdater()
    
    private let repoGitURL = "https://github.com/ssayoglu/catitscattt.git"
    private let latestCommitAPIURL = "https://api.github.com/repos/ssayoglu/catitscattt/commits/main"
    private let checkIntervalSeconds: TimeInterval = 30 * 60 // 30 dakikada bir (GitHub API limitine saygılı)
    
    private var periodicTimer: Timer?
    private var isUpdating: Bool = false
    private var failedSHAThisSession: String?
    
    var isAutoUpdateEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: "DesktopCat.autoUpdateEnabled") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "DesktopCat.autoUpdateEnabled")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "DesktopCat.autoUpdateEnabled")
            if newValue {
                startPeriodicChecks()
            } else {
                periodicTimer?.invalidate()
                periodicTimer = nil
            }
        }
    }
    
    /// Kurulu paketin gömülü Git commit SHA'sı (Info.plist'ten)
    var installedCommitSHA: String {
        if let sha = Bundle.main.object(forInfoDictionaryKey: "DesktopCatCommitSHA") as? String, !sha.isEmpty {
            return sha
        }
        return UserDefaults.standard.string(forKey: "DesktopCat.installedCommitSHA") ?? ""
    }
    
    /// Kurulu paketin commit tarihi (yerel daha yeni derlemeyi yanlışlıkla eski sürüme düşürmemek için)
    private var installedCommitDate: Date? {
        guard let dateStr = Bundle.main.object(forInfoDictionaryKey: "DesktopCatCommitDate") as? String,
              !dateStr.isEmpty else { return nil }
        return parseISO8601(dateStr)
    }
    
    var shortVersionLabel: String {
        let ver = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let sha = installedCommitSHA
        if sha.count >= 7 {
            return "v\(ver) (\(sha.prefix(7)))"
        }
        return "v\(ver)"
    }
    
    // MARK: - Lifecycle
    
    /// Uygulama açılışında başlar: 5 sn sonra ilk kontrolü yapar ve her 30 dakikada bir tekrarlar.
    func startPeriodicChecks() {
        periodicTimer?.invalidate()
        guard isAutoUpdateEnabled else { return }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.checkForUpdates(manual: false)
        }
        
        let timer = Timer(timeInterval: checkIntervalSeconds, repeats: true) { [weak self] _ in
            self?.checkForUpdates(manual: false)
        }
        RunLoop.main.add(timer, forMode: .common)
        periodicTimer = timer
    }
    
    // MARK: - Update Check
    
    func checkForUpdates(manual: Bool = false) {
        if !manual && !isAutoUpdateEnabled { return }
        if isUpdating {
            if manual {
                DispatchQueue.main.async {
                    self.showAlert(title: "Güncelleniyor", message: "Yeni sürüm şu an arka planda indiriliyor ve derleniyor. Birkaç saniye içinde otomatik yeniden başlayacak.")
                }
            }
            return
        }
        
        guard let url = URL(string: latestCommitAPIURL) else { return }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("DesktopCat-AutoUpdater", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            
            guard let data = data, error == nil,
                  let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                if manual {
                    DispatchQueue.main.async {
                        self.showAlert(title: "Bağlantı Hatası", message: "GitHub güncelleme sunucusuna ulaşılamadı. İnternet bağlantınızı kontrol edin.")
                    }
                }
                return
            }
            
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let latestSHA = json["sha"] as? String,
                  !latestSHA.isEmpty else {
                return
            }
            
            let commitDict = json["commit"] as? [String: Any]
            let committerDict = commitDict?["committer"] as? [String: Any]
            let latestDateStr = committerDict?["date"] as? String
            let latestDate = latestDateStr.flatMap { self.parseISO8601($0) }
            let commitMessage = (commitDict?["message"] as? String)?
                .components(separatedBy: .newlines).first ?? ""
            
            let currentSHA = self.installedCommitSHA
            
            // Zaten aynı commit kuruluysa günceldir
            if !currentSHA.isEmpty && currentSHA == latestSHA {
                if manual {
                    DispatchQueue.main.async {
                        self.showAlert(title: "Güncel", message: "En son sürümü (\(self.shortVersionLabel)) kullanıyorsunuz.")
                    }
                }
                return
            }
            
            // Eğer yerel paket, GitHub'daki son commit'ten daha yeni bir geliştirici derlemesiyse eski sürüme düşürme
            if !manual, let localDate = self.installedCommitDate, let remoteDate = latestDate, remoteDate < localDate {
                return
            }
            
            // Bu oturumda aynı SHA için derleme başarısız olduysa sonsuz döngüye girme
            if !manual && self.failedSHAThisSession == latestSHA {
                return
            }
            
            // Otomatik güncelleme başlat!
            self.performSilentSelfUpdate(targetSHA: latestSHA, commitMessage: commitMessage, manual: manual)
        }.resume()
    }
    
    // MARK: - Silent Build & Atomic Self-Replace
    
    private func performSilentSelfUpdate(targetSHA: String, commitMessage: String, manual: Bool) {
        isUpdating = true
        
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            
            let tmpDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("DesktopCatUpdate-\(UUID().uuidString)")
            
            do {
                try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            } catch {
                self.finishUpdateWithFailure(targetSHA: targetSHA, manual: manual, reason: "Geçici klasör oluşturulamadı.")
                return
            }
            
            // 1. Repoyu hızlıca (shallow) klonla ve derle — mevcut uygulama bu sırada kesintisiz çalışır!
            let buildScript = """
            set -e
            export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
            cd "\(tmpDir.path)"
            git clone --depth 1 "\(self.repoGitURL)" .
            chmod +x build.sh
            bash build.sh
            test -x "\(tmpDir.path)/DesktopCat.app/Contents/MacOS/DesktopCat"
            """
            
            let buildProcess = Process()
            buildProcess.executableURL = URL(fileURLWithPath: "/bin/bash")
            buildProcess.arguments = ["-c", buildScript]
            
            let logPipe = Pipe()
            buildProcess.standardOutput = logPipe
            buildProcess.standardError = logPipe
            
            do {
                try buildProcess.run()
                buildProcess.waitUntilExit()
            } catch {
                try? FileManager.default.removeItem(at: tmpDir)
                self.finishUpdateWithFailure(targetSHA: targetSHA, manual: manual, reason: "Güncelleme süreci başlatılamadı.")
                return
            }
            
            let logData = logPipe.fileHandleForReading.readDataToEndOfFile()
            try? logData.write(to: URL(fileURLWithPath: "/tmp/desktopcat_update.log"))
            
            guard buildProcess.terminationStatus == 0 else {
                try? FileManager.default.removeItem(at: tmpDir)
                self.finishUpdateWithFailure(targetSHA: targetSHA, manual: manual, reason: "Yeni sürüm derlenemedi (detay: /tmp/desktopcat_update.log).")
                return
            }
            
            // 2. Hedef .app konumunu belirle (çalışan mevcut bundle konumu; yoksa /Applications/DesktopCat.app)
            let currentBundlePath = Bundle.main.bundlePath
            let targetAppPath: String
            if currentBundlePath.hasSuffix(".app") && FileManager.default.isWritableFile(atPath: (currentBundlePath as NSString).deletingLastPathComponent) {
                targetAppPath = currentBundlePath
            } else {
                targetAppPath = "/Applications/DesktopCat.app"
            }
            
            let newAppPath = tmpDir.appendingPathComponent("DesktopCat.app").path
            let currentPID = ProcessInfo.processInfo.processIdentifier
            
            UserDefaults.standard.set(targetSHA, forKey: "DesktopCat.installedCommitSHA")
            UserDefaults.standard.synchronize()
            
            // 3. Bağımsız (detached) kabuk betiği ile mevcut uygulamayı kapat, yenisini kopyala ve başlat!
            let swapScript = """
            export PATH="/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
            sleep 0.4
            kill \(currentPID) 2>/dev/null || true
            sleep 0.6
            kill -9 \(currentPID) 2>/dev/null || true
            rm -rf "\(targetAppPath)"
            cp -R "\(newAppPath)" "\(targetAppPath)"
            rm -rf "\(tmpDir.path)"
            open "\(targetAppPath)"
            """
            
            let swapProcess = Process()
            swapProcess.executableURL = URL(fileURLWithPath: "/bin/bash")
            swapProcess.arguments = ["-c", "nohup /bin/bash -c '\(swapScript.replacingOccurrences(of: "'", with: "'\\''"))' >/tmp/desktopcat_swap.log 2>&1 &"]
            
            do {
                try swapProcess.run()
            } catch {
                try? FileManager.default.removeItem(at: tmpDir)
                self.finishUpdateWithFailure(targetSHA: targetSHA, manual: manual, reason: "Uygulama değiştirilemedi.")
            }
        }
    }
    
    private func finishUpdateWithFailure(targetSHA: String, manual: Bool, reason: String) {
        self.isUpdating = false
        self.failedSHAThisSession = targetSHA
        if manual {
            DispatchQueue.main.async {
                self.showAlert(title: "Güncelleme Başarısız", message: reason)
            }
        }
    }
    
    private func parseISO8601(_ str: String) -> Date? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: str) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: str)
    }
    
    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Tamam")
        alert.runModal()
    }
}
