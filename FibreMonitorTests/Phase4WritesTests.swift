import XCTest
@testable import FibreMonitor

final class Phase4WritesTests: XCTestCase {

    // MARK: - #198 Device Rename

    func testValidateDeviceAliasBoundsAndPrintableRules() throws {
        XCTAssertEqual(try HuaweiOntClient.validateDeviceAlias("  Studio Mac  "), "Studio Mac")
        XCTAssertEqual(try HuaweiOntClient.validateDeviceAlias(String(repeating: "a", count: 64)).utf8.count, 64)

        for empty in ["", "   ", "\n\t "] {
            XCTAssertThrowsError(try HuaweiOntClient.validateDeviceAlias(empty)) { error in
                XCTAssertEqual(error as? OntError, .invalidDeviceAlias)
            }
        }

        XCTAssertThrowsError(try HuaweiOntClient.validateDeviceAlias(String(repeating: "a", count: 65))) { error in
            XCTAssertEqual(error as? OntError, .invalidDeviceAlias)
        }
        // Multi-byte UTF-8 > 64 bytes (17 x 4 = 68 bytes) must be rejected.
        XCTAssertThrowsError(try HuaweiOntClient.validateDeviceAlias(String(repeating: "😀", count: 17))) { error in
            XCTAssertEqual(error as? OntError, .invalidDeviceAlias)
        }
        for badChar in ["Bad\u{00}Name", "Line\nBreak", "Del\u{7F}Char"] {
            XCTAssertThrowsError(try HuaweiOntClient.validateDeviceAlias(badChar)) { error in
                XCTAssertEqual(error as? OntError, .invalidDeviceAlias)
            }
        }
    }

    func testRenameDevicePostsExactRequest198AndRefetchesDevices() async throws {
        let transport = FakeTransport()
        transport.on("/index.asp", Fixtures.indexPage)
        transport.on("/asp/GetRandCount.asp", Fixtures.token)
        transport.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        transport.on("/login.cgi", Fixtures.loginOk)
        transport.on("/html/bbsp/userdevinfo/set.cgi", "")
        transport.on("/html/amp/common/wlan_list.asp", Fixtures.gnmtnWlanList())
        transport.on("/html/bbsp/common/GetLanUserDevInfo.asp", Fixtures.renamedGnmtnDevices(laptopAlias: "Studio\\x20Laptop"))
        transport.on("/html/bbsp/common/GetLanUserDhcpInfo.asp", Fixtures.gnmtnDhcpInfo)

        let client = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: transport
        )
        let device = OntDevice(
            domain: "InternetGatewayDevice.LANDevice.1.X_HW_UserDev.2",
            mac: "02:00:5e:00:00:03",
            ip: "192.168.2.2",
            hostName: "Work-Laptop",
            routerAlias: "Laptop Alias",
            dhcpVendor: "MSFT 5.0",
            port: .wifi5(ssidIndex: 2),
            isOnline: true,
            connectedTime: "0:9",
            userSpecifiedDeviceType: "3"
        )

        let updated = try await client.renameDevice(device, alias: "  Studio Laptop  ")
        XCTAssertFalse(updated.isEmpty)

        let post = try XCTUnwrap(transport.requests.first { $0.path.hasPrefix("/html/bbsp/userdevinfo/set.cgi") })
        XCTAssertEqual(post.method, .post)
        XCTAssertFalse(post.ajax)
        XCTAssertEqual(
            post.path,
            "/html/bbsp/userdevinfo/set.cgi?x=InternetGatewayDevice.LANDevice.1.X_HW_UserDev.2&RequestFile=html/bbsp/userdevinfo/userdetdevinfo.asp"
        )
        XCTAssertEqual(post.form.map(\.0), ["x.UserDevAlias", "x.UserSpecifiedDeviceType", "x.X_HW_Token"])
        XCTAssertEqual(post.form.map(\.1), [
            "Studio Laptop",
            "3",
            "0f1e2d3c4b5a69788796a5b4c3d2e1f00f1e2d3c4b5a69788796a5b4c3d2e1f0"
        ])
        XCTAssertTrue(transport.paths().contains("/html/bbsp/common/GetLanUserDevInfo.asp"))
    }

    func testRenameDeviceIsConfirmedByTheRouterList() async throws {
        let transport = renameTransport()
        let client = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: transport,
            confirmationDelay: 0
        )

        // The router keeps the old name.
        do {
            _ = try await client.renameDevice(laptop, alias: "Studio Laptop")
            XCTFail("Expected notConfirmed")
        } catch {
            XCTAssertEqual(error as? OntError, .notConfirmed)
        }

        // The new name only shows up on the second read.
        transport.on("/html/bbsp/common/GetLanUserDevInfo.asp",
                     Fixtures.gnmtnDevices,
                     Fixtures.renamedGnmtnDevices(laptopAlias: "Studio\\x20Laptop"))
        let renamed = try await client.renameDevice(laptop, alias: "Studio Laptop")
        XCTAssertEqual(renamed.first { $0.mac == laptop.mac }?.routerAlias, "Studio Laptop")

        // Firmware that escapes UTF-8 byte by byte still counts as confirmed.
        transport.on("/html/bbsp/common/GetLanUserDevInfo.asp", Fixtures.renamedGnmtnDevices(laptopAlias: "Caf\\xc3\\xa9"))
        _ = try await client.renameDevice(laptop, alias: "Café")
    }

    @MainActor
    func testUnconfirmedRenameKeepsTheLocalNickname() async {
        let suiteName = "Phase4WritesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore())
        settings.addProfile(RouterProfile.mtnTemplate(), password: "secret")
        settings.setAlias("Local Phone Nickname", for: laptop.mac)

        let vm = MonitorViewModel(settings: settings, transport: renameTransport())
        do {
            try await vm.renameDeviceOnRouter(laptop, alias: "New Router Name")
            XCTFail("Expected notConfirmed")
        } catch {
            XCTAssertEqual(error as? OntError, .notConfirmed)
        }
        XCTAssertEqual(settings.alias(for: laptop.mac), "Local Phone Nickname")
        XCTAssertNil(vm.actionMessage)
    }

    private var laptop: OntDevice {
        OntDevice(
            domain: "InternetGatewayDevice.LANDevice.1.X_HW_UserDev.2",
            mac: "02:00:5e:00:00:03",
            ip: "192.168.2.2",
            hostName: "Work-Laptop",
            routerAlias: "Laptop Alias",
            dhcpVendor: "MSFT 5.0",
            port: .wifi5(ssidIndex: 2),
            isOnline: true,
            connectedTime: "0:9",
            userSpecifiedDeviceType: "3"
        )
    }

    /// A router that accepts the rename request but keeps listing the old name.
    private func renameTransport() -> FakeTransport {
        let transport = FakeTransport()
        transport.on("/index.asp", Fixtures.indexPage)
        transport.on("/asp/GetRandCount.asp", Fixtures.token)
        transport.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        transport.on("/login.cgi", Fixtures.loginOk)
        transport.on("/html/bbsp/userdevinfo/set.cgi", "")
        transport.on("/html/bbsp/common/GetLanUserDevInfo.asp", Fixtures.gnmtnDevices)
        return transport
    }

    func testRenameDeviceRejectsMissingDomainAndInvalidAlias() async {
        let transport = FakeTransport()
        let client = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: transport
        )
        let hostOnlyDevice = OntDevice(
            domain: "InternetGatewayDevice.LANDevice.1.Hosts.Host.1",
            mac: "02:00:5e:00:00:99",
            ip: "192.168.100.99",
            hostName: "Host",
            routerAlias: "",
            dhcpVendor: "",
            port: .lan(1),
            isOnline: true,
            connectedTime: "0:1"
        )

        do {
            _ = try await client.renameDevice(hostOnlyDevice, alias: "Valid")
            XCTFail("Expected rejection for non-UserDev domain")
        } catch let error as OntError {
            XCTAssertEqual(error, .badResponse("device record"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(transport.requests.isEmpty)

        let validDomainDevice = OntDevice(
            domain: "InternetGatewayDevice.LANDevice.1.X_HW_UserDev.1",
            mac: "02:00:5e:00:00:02",
            ip: "192.168.100.10",
            hostName: "",
            routerAlias: "",
            dhcpVendor: "",
            port: .wifi24(ssidIndex: 1),
            isOnline: true,
            connectedTime: "1:0"
        )
        do {
            _ = try await client.renameDevice(validDomainDevice, alias: "   ")
            XCTFail("Expected invalidDeviceAlias")
        } catch let error as OntError {
            XCTAssertEqual(error, .invalidDeviceAlias)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertTrue(transport.requests.isEmpty)
    }

    // MARK: - Strict WlanBasic Parsing & #704 Wi-Fi Credential Edit

    func testMissingEditFieldsCatchesMaskedPasswordAndMissingRecords() {
        let validConfigs = HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic())
        let c2 = validConfigs.first { $0.ssidIndex == 2 }!
        XCTAssertTrue(c2.missingEditFields.isEmpty)
        XCTAssertTrue(c2.authMode.isEditableWpa2Or3Psk)

        let masked = HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic(passwordMask: true)).first { $0.ssidIndex == 2 }!
        XCTAssertTrue(masked.missingEditFields.contains("PreSharedKey"))

        let noWpsHtml = Fixtures.gnmtnWlanBasic().replacingOccurrences(of: "new stWpsPin(", with: "new stWpsDisabled(")
        let noWps = HuaweiOntClient.parseWlanBasic(noWpsHtml).first { $0.ssidIndex == 2 }!
        XCTAssertTrue(noWps.missingEditFields.contains("WPS parameters"))

        let noWifiHtml = Fixtures.gnmtnWlanBasic().replacingOccurrences(of: "new stWlanWifi(", with: "new stWlanWifiDisabled(")
        let noWifi = HuaweiOntClient.parseWlanBasic(noWifiHtml).first { $0.ssidIndex == 2 }!
        XCTAssertTrue(noWifi.missingEditFields.contains("w.Standard"))
    }

    func testValidateWifiCredentialsEnforcesSsidAndPassphraseRules() throws {
        try HuaweiOntClient.validateWifiCredentials(ssid: String(repeating: "S", count: 32), password: "12345678")
        try HuaweiOntClient.validateWifiCredentials(ssid: "My Home Wi-Fi", password: String(repeating: "A", count: 63))

        for badSsid in ["", "   ", String(repeating: "S", count: 33), String(repeating: "🔥", count: 9), "Bad\nSSID"] {
            XCTAssertThrowsError(try HuaweiOntClient.validateWifiCredentials(ssid: badSsid, password: "validpass1")) { err in
                XCTAssertEqual(err as? OntError, .invalidWifiSsid)
            }
        }

        for badPwd in ["1234567", String(repeating: "P", count: 64), "passwörd1", "bad\tpass1"] {
            XCTAssertThrowsError(try HuaweiOntClient.validateWifiCredentials(ssid: "ValidSSID", password: badPwd)) { err in
                XCTAssertEqual(err as? OntError, .invalidWifiPassword)
            }
        }
    }

    func testWifiEditRequestBuildsExact704PayloadUsingParsedValuesNotConstants() throws {
        // Use non-capture values on WLANConfiguration.3 to verify every preserved field comes from parsed WlanBasic.asp.
        let customWlanBasic = """
        <!DOCTYPE html><html><head><script>
        var wifiPasswordMask='0';
        var kppUsedFlag='0';
        function stWlan(domain,name,enable,ssid,wlHide,DeviceNum,wmmEnable,BeaconType,BasicEncryptionModes,BasicAuthenticationMode,KeyIndex,EncryptionLevel,WPAEncryptionModes,WPAAuthenticationMode,IEEE11iEncryptionModes,IEEE11iAuthenticationMode,X_HW_WPAand11iEncryptionModes,X_HW_WPAand11iAuthenticationMode,WPARekey,RadiusServer,RadiusPort,RadiusKey,X_HW_ServiceEnable,LowerLayers,X_HW_WAPIEncryptionModes,X_HW_WAPIAuthenticationMode,X_HW_WAPIServer,X_HW_WAPIPort,X_HW_WPSConfigurated,UAPSDEnable,IsolationEnable) { this.domain = domain; }
        function stPreSharedKey(domain, psk, kpp) { this.domain = domain; }
        function stWpsPin(domain, X_HW_ConfigMethod, DevicePassword, X_HW_PinGenerator, Enable) { this.domain = domain; }
        function stWlanWifi(domain,name,enable,ssid,mode,channel,power,Country,AutoChannelEnable,channelWidth) { this.domain = domain; }
        var WlanWifiArr = new Array(new stWlanWifi("InternetGatewayDevice\\x2eLANDevice\\x2e1\\x2eWLANConfiguration\\x2e3","ath3","1","OldHome","11ac","36","80","NG","0","2"),null);
        var WlanArr = new Array(new stWlan("InternetGatewayDevice\\x2eLANDevice\\x2e1\\x2eWLANConfiguration\\x2e3","ath3","1","OldHome","0","16","0","11i","None","None","2","64\\x2dbit","TKIPEncryption","PSKAuthentication","AESEncryption","PSKAuthentication","AESEncryption","PSKAuthentication","7200","","1812","KEY99","1","InternetGatewayDevice\\x2eLANDevice\\x2e1\\x2eWiFi\\x2eRadio\\x2e2","SMS4","WAPIPSK","","3810","2","0","0"),null);
        var wpaPskKey = new Array(new stPreSharedKey("InternetGatewayDevice\\x2eLANDevice\\x2e1\\x2eWLANConfiguration\\x2e3\\x2ePreSharedKey\\x2e1","OldSecret99",""),null);
        var wpsPinNum = new Array(new stWpsPin("InternetGatewayDevice\\x2eLANDevice\\x2e1\\x2eWLANConfiguration\\x2e3\\x2eWPS","PushButton","87654321","STA","1"),null);
        </script></head></html>
        """

        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(customWlanBasic).first)
        let req = try HuaweiOntClient.wifiEditRequest(
            config: cfg,
            newSsid: "NewHome5G",
            newPassword: "NewSecret!42",
            token: "tok704"
        )

        XCTAssertEqual(req.method, .post)
        XCTAssertFalse(req.ajax)
        XCTAssertEqual(
            req.path,
            "/html/amp/wlanbasic/set.cgi"
                + "?c1=InternetGatewayDevice.X_HW_DEBUG.WLANConfigAction"
                + "&w=InternetGatewayDevice.X_HW_DEBUG.AMP.WifiCoverSetWlanBasic"
                + "&y=InternetGatewayDevice.LANDevice.1.WLANConfiguration.3"
                + "&z=InternetGatewayDevice.LANDevice.1.WLANConfiguration.3.WPS"
                + "&k=InternetGatewayDevice.LANDevice.1.WLANConfiguration.3.PreSharedKey.1"
                + "&c2=InternetGatewayDevice.X_HW_DEBUG.WLANConfigAction"
                + "&RequestFile=html/amp/wlanbasic/WlanBasic.asp"
        )

        let expectedKeys = [
            "y.Enable", "y.SSIDAdvertisementEnabled", "y.SSID", "y.X_HW_AssociateNum",
            "y.BeaconType", "y.IEEE11iAuthenticationMode", "y.IEEE11iEncryptionModes",
            "k.PreSharedKey", "y.X_HW_GroupRekey",
            "z.Enable", "z.X_HW_ConfigMethod", "z.X_HW_PinGenerator", "z.DevicePassword",
            "w.SsidInst", "w.SSID", "w.Enable", "w.Standard",
            "w.BasicAuthenticationMode", "w.BasicEncryptionModes",
            "w.WPAAuthenticationMode", "w.WPAEncryptionModes",
            "w.IEEE11iAuthenticationMode", "w.IEEE11iEncryptionModes",
            "w.MixAuthenticationMode", "w.MixEncryptionModes",
            "w.SSIDAdvertisementEnabled", "w.WMMEnable", "w.MaxAssociateNum",
            "w.BeaconType", "w.WEPEncryptionLevel", "w.WEPKeyIndex", "w.Key",
            "c1.ActionType", "c2.ActionType", "c2.SSIDList", "x.X_HW_Token"
        ]
        XCTAssertEqual(req.form.count, 36)
        XCTAssertEqual(req.form.map(\.0), expectedKeys)

        let values = Dictionary(uniqueKeysWithValues: req.form)
        // User-edited fields (4 fields take the new user inputs: y.SSID, w.SSID, k.PreSharedKey, w.Key)
        XCTAssertNotEqual(cfg.psk, "NewSecret!42")
        XCTAssertEqual(values["y.SSID"], "NewHome5G")
        XCTAssertEqual(values["w.SSID"], "NewHome5G")
        XCTAssertEqual(values["k.PreSharedKey"], "NewSecret!42")
        XCTAssertEqual(values["w.Key"], "NewSecret!42")
        XCTAssertEqual(values["w.Key"], values["k.PreSharedKey"])
        // Non-capture parsed fields preserved dynamically
        XCTAssertEqual(values["y.SSIDAdvertisementEnabled"], "0")
        XCTAssertEqual(values["w.SSIDAdvertisementEnabled"], "0")
        XCTAssertEqual(values["y.X_HW_AssociateNum"], "16")
        XCTAssertEqual(values["w.MaxAssociateNum"], "16")
        XCTAssertEqual(values["w.WMMEnable"], "0")
        XCTAssertEqual(values["y.IEEE11iEncryptionModes"], "AESEncryption")
        XCTAssertEqual(values["w.IEEE11iEncryptionModes"], "AESEncryption")
        XCTAssertEqual(values["y.X_HW_GroupRekey"], "7200")
        XCTAssertEqual(values["z.Enable"], "1")
        XCTAssertEqual(values["z.X_HW_ConfigMethod"], "PushButton")
        XCTAssertEqual(values["z.X_HW_PinGenerator"], "STA")
        XCTAssertEqual(values["z.DevicePassword"], "87654321")
        XCTAssertEqual(values["w.SsidInst"], "3")
        XCTAssertEqual(values["c2.SSIDList"], "3")
        XCTAssertEqual(values["w.Standard"], "11ac")
        XCTAssertEqual(values["w.WEPEncryptionLevel"], "64-bit")
        XCTAssertEqual(values["w.WEPKeyIndex"], "2")
        XCTAssertEqual(values["x.X_HW_Token"], "tok704")
    }

    func testWifiEditRequestRefusesWpa3Wpa2Wpa3WpaWpa2OpenAndMasked() throws {
        let wpa3Html = Fixtures.gnmtnWlanBasic().replacingOccurrences(
            of: #""11i","None","None","1","104\x2dbit","TKIPEncryption","PSKAuthentication","TKIPandAESEncryption","PSKAuthentication","TKIPandAESEncryption","PSKAuthentication""#,
            with: #""WPA3","None","None","1","104\x2dbit","TKIPEncryption","EAPAuthentication","AESEncryption","EAPAuthentication","AESEncryption","SAEAuthentication""#
        )
        let wpa3Cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(wpa3Html).first { $0.ssidIndex == 2 })
        XCTAssertEqual(wpa3Cfg.authMode, .wpa3Psk)
        XCTAssertFalse(wpa3Cfg.authMode.isEditableWpa2Or3Psk)
        XCTAssertThrowsError(try HuaweiOntClient.wifiEditRequest(config: wpa3Cfg, newSsid: "Wpa3Net", newPassword: "StrongPassword1", token: "tok3")) { err in
            XCTAssertEqual(err as? OntError, .unsupportedWifiSecurity("WPA3-SAE"))
            XCTAssertEqual(err.localizedDescription, "This network uses WPA3-SAE. Change it in the router's web page.")
        }

        let wpa23Html = Fixtures.gnmtnWlanBasic().replacingOccurrences(
            of: #""11i","None","None","1","104\x2dbit","TKIPEncryption","PSKAuthentication","TKIPandAESEncryption","PSKAuthentication","TKIPandAESEncryption","PSKAuthentication""#,
            with: #""WPA2/WPA3","None","None","1","104\x2dbit","TKIPEncryption","EAPAuthentication","AESEncryption","EAPAuthentication","AESEncryption","PSKandSAEAuthentication""#
        )
        let wpa23Cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(wpa23Html).first { $0.ssidIndex == 2 })
        XCTAssertEqual(wpa23Cfg.authMode, .wpa2Wpa3Psk)
        XCTAssertFalse(wpa23Cfg.authMode.isEditableWpa2Or3Psk)
        XCTAssertThrowsError(try HuaweiOntClient.wifiEditRequest(config: wpa23Cfg, newSsid: "Wpa23Net", newPassword: "StrongPassword1", token: "tok4")) { err in
            XCTAssertEqual(err as? OntError, .unsupportedWifiSecurity("WPA2/WPA3-PSK"))
            XCTAssertEqual(err.localizedDescription, "This network uses WPA2/WPA3-PSK. Change it in the router's web page.")
        }

        let all = HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic())
        let c1WpaWpa2 = try XCTUnwrap(all.first { $0.ssidIndex == 1 })
        XCTAssertTrue(c1WpaWpa2.authMode.isEditableWpa2Or3Psk)
        let mixedRequest = try HuaweiOntClient.wifiEditRequest(config: c1WpaWpa2, newSsid: "MixedNet", newPassword: "Password123", token: "t")
        let mixedFields = Dictionary(mixedRequest.form, uniquingKeysWith: { _, latest in latest })
        XCTAssertEqual(mixedFields["y.BeaconType"], "WPAand11i")
        XCTAssertEqual(mixedFields["y.SSID"], "MixedNet")
        XCTAssertEqual(mixedFields["k.PreSharedKey"], "Password123")
        XCTAssertEqual(mixedFields["w.MixAuthenticationMode"], "PSKAuthentication")
        XCTAssertEqual(mixedFields["w.MixEncryptionModes"], "TKIPandAESEncryption")
        XCTAssertEqual(mixedFields["w.WPAEncryptionModes"], "TKIPEncryption")

        let c5Open = try XCTUnwrap(all.first { $0.ssidIndex == 5 })
        XCTAssertThrowsError(try HuaweiOntClient.wifiEditRequest(config: c5Open, newSsid: "X", newPassword: "Password123", token: "t")) { err in
            XCTAssertEqual(err as? OntError, .unsupportedWifiSecurity(WifiAuthMode.open.displayName))
        }

        let masked = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic(passwordMask: true)).first { $0.ssidIndex == 2 })
        XCTAssertThrowsError(try HuaweiOntClient.wifiEditRequest(config: masked, newSsid: "X", newPassword: "Password123", token: "t")) { err in
            guard case .incompleteWifiConfig(let missing) = err as? OntError else {
                return XCTFail("Expected incompleteWifiConfig, got \(err)")
            }
            XCTAssertTrue(missing.contains("PreSharedKey"))
        }
    }

    func testUpdateWifiCredentialsHandlesExpectedDropAndSuccess() async throws {
        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic()).first { $0.ssidIndex == 2 })

        // Case A: connection drops immediately on #704 POST (iPhone was on that Wi-Fi).
        let dropping = DropOnPathTransport(dropPrefix: "/html/amp/wlanbasic/set.cgi")
        dropping.on("/index.asp", Fixtures.indexPage)
        dropping.on("/asp/GetRandCount.asp", Fixtures.token)
        dropping.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        dropping.on("/html/amp/wlanbasic/WlanBasic.asp", Fixtures.gnmtnWlanBasic())
        dropping.on("/login.cgi", Fixtures.loginOk)

        let dropClient = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: dropping
        )
        let dropResult = try await dropClient.updateWifiCredentials(
            config: cfg,
            newSsid: "Renamed5G",
            newPassword: "NewPassword!9"
        )
        XCTAssertTrue(dropResult.connectionDropped)
        XCTAssertNil(dropResult.wifi)

        // Case B: #704 succeeds and WlanBasic.asp shows the new settings on the second read.
        let succeeding = FakeTransport()
        succeeding.on("/index.asp", Fixtures.indexPage)
        succeeding.on("/asp/GetRandCount.asp", Fixtures.token)
        succeeding.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        succeeding.on("/html/amp/wlanbasic/WlanBasic.asp",
                      Fixtures.gnmtnWlanBasic(),
                      Fixtures.gnmtnWlanBasic(),
                      Fixtures.editedGnmtnWlanBasic(ssid: "Renamed5G", password: "NewPassword!9"))
        succeeding.on("/login.cgi", Fixtures.loginOk)
        succeeding.on("/html/amp/wlanbasic/set.cgi", "")
        succeeding.on("/html/amp/common/wlan_list.asp", Fixtures.gnmtnWlanList())

        let okClient = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: succeeding,
            confirmationDelay: 0
        )
        let okResult = try await okClient.updateWifiCredentials(
            config: cfg,
            newSsid: "Renamed5G",
            newPassword: "NewPassword!9"
        )
        XCTAssertFalse(okResult.connectionDropped)
        XCTAssertNotNil(okResult.wifi)
        XCTAssertTrue(succeeding.paths().contains("/html/amp/wlanbasic/set.cgi"))
    }

    func testUpdateWifiCredentialsReportsNotConfirmedWhenTheRouterKeepsOldSettings() async throws {
        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic()).first { $0.ssidIndex == 2 })
        let cases: [(ssid: String, pageAfterSaving: String)] = [
            ("Renamed5G", Fixtures.gnmtnWlanBasic()),
            // Only the passphrase changes, so the matching name proves nothing.
            (cfg.ssid, Fixtures.gnmtnWlanBasic()),
            // The router kept the new name but not the new passphrase.
            ("Renamed5G", Fixtures.editedGnmtnWlanBasic(ssid: "Renamed5G", password: "old-password")),
        ]
        for (ssid, page) in cases {
            let client = wifiClient(pageAfterSaving: page)
            do {
                _ = try await client.updateWifiCredentials(config: cfg, newSsid: ssid, newPassword: "NewPassword!9")
                XCTFail("Expected notConfirmed for \(ssid)")
            } catch {
                XCTAssertEqual(error as? OntError, .notConfirmed)
            }
        }
    }

    func testUpdateWifiCredentialsConfirmsAPassphraseOnlyChange() async throws {
        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic()).first { $0.ssidIndex == 2 })
        let client = wifiClient(pageAfterSaving: Fixtures.editedGnmtnWlanBasic(password: "NewPassword!9"))
        let result = try await client.updateWifiCredentials(config: cfg, newSsid: cfg.ssid, newPassword: "NewPassword!9")
        XCTAssertFalse(result.connectionDropped)
    }

    func testUpdateWifiCredentialsReportsPermissionDenied() async throws {
        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic()).first { $0.ssidIndex == 2 })
        let client = wifiClient(pageAfterSaving: Fixtures.gnmtnWlanBasic(), saveReply: "<html>Err_No_Right</html>")
        do {
            _ = try await client.updateWifiCredentials(config: cfg, newSsid: "Renamed5G", newPassword: "NewPassword!9")
            XCTFail("Expected permission denied")
        } catch {
            XCTAssertEqual(error as? OntError, .wifiModificationNotAllowed)
        }
    }

    func testUpdateWifiCredentialsTreatsLosingTheRouterWhileConfirmingAsADrop() async throws {
        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic()).first { $0.ssidIndex == 2 })
        let transport = DropOnPathTransport(dropPrefix: "/html/amp/wlanbasic/WlanBasic.asp", after: "/html/amp/wlanbasic/set.cgi")
        transport.on("/index.asp", Fixtures.indexPage)
        transport.on("/asp/GetRandCount.asp", Fixtures.token)
        transport.on("/login.cgi", Fixtures.loginOk)
        transport.on("/html/amp/wlanbasic/WlanBasic.asp", Fixtures.gnmtnWlanBasic())
        transport.on("/html/amp/wlanbasic/set.cgi", "")
        let client = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: transport,
            confirmationDelay: 0
        )
        let result = try await client.updateWifiCredentials(config: cfg, newSsid: "Renamed5G", newPassword: "NewPassword!9")
        XCTAssertTrue(result.connectionDropped)
    }

    /// A client whose router shows `pageAfterSaving` once the settings were sent.
    private func wifiClient(pageAfterSaving: String, saveReply: String = "") -> HuaweiOntClient {
        let transport = FakeTransport()
        transport.on("/index.asp", Fixtures.indexPage)
        transport.on("/asp/GetRandCount.asp", Fixtures.token)
        transport.on("/login.cgi", Fixtures.loginOk)
        transport.on("/html/amp/wlanbasic/WlanBasic.asp", Fixtures.gnmtnWlanBasic(), pageAfterSaving)
        transport.on("/html/amp/wlanbasic/set.cgi", saveReply)
        transport.on("/html/amp/common/wlan_list.asp", Fixtures.gnmtnWlanList())
        return HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: transport,
            confirmationDelay: 0
        )
    }

    // MARK: - ViewModel Phase 4 Writes & Radio Safety

    @MainActor
    func testMonitorViewModelRenameClearsLocalOverrideAndWifiDropMarksDisconnected() async throws {
        let transport = DropOnPathTransport(dropPrefix: "/html/amp/wlanbasic/set.cgi")
        transport.on("/index.asp", Fixtures.indexPage)
        transport.on("/asp/GetRandCount.asp", Fixtures.token)
        transport.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        transport.on("/html/amp/wlanbasic/WlanBasic.asp", Fixtures.gnmtnWlanBasic())
        transport.on("/login.cgi", Fixtures.loginOk)
        transport.on("/html/bbsp/userdevinfo/set.cgi", "")
        transport.on("/html/amp/common/wlan_list.asp", Fixtures.gnmtnWlanList())
        transport.on("/html/bbsp/common/GetLanUserDevInfo.asp", Fixtures.renamedGnmtnDevices(laptopAlias: "New\\x20Router\\x20Name"))
        transport.on("/html/bbsp/common/GetLanUserDhcpInfo.asp", Fixtures.gnmtnDhcpInfo)

        let suiteName = "Phase4WritesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = SettingsStore(defaults: defaults, passwordStore: InMemoryPasswordStore())
        settings.addProfile(RouterProfile.mtnTemplate(), password: "secret")
        settings.setAlias("Local Phone Nickname", for: "02:00:5e:00:00:03")
        XCTAssertNotNil(settings.alias(for: "02:00:5e:00:00:03"))

        let vm = MonitorViewModel(settings: settings, transport: transport)
        let device = OntDevice(
            domain: "InternetGatewayDevice.LANDevice.1.X_HW_UserDev.2",
            mac: "02:00:5e:00:00:03",
            ip: "192.168.2.2",
            hostName: "Work-Laptop",
            routerAlias: "Old",
            dhcpVendor: "",
            port: .wifi5(ssidIndex: 2),
            isOnline: true,
            connectedTime: "0:9",
            userSpecifiedDeviceType: "3"
        )
        try await vm.renameDeviceOnRouter(device, alias: "New Router Name")
        XCTAssertNil(settings.alias(for: "02:00:5e:00:00:03"))
        XCTAssertEqual(vm.devices.count, 3)

        let cfg = try XCTUnwrap(HuaweiOntClient.parseWlanBasic(Fixtures.gnmtnWlanBasic()).first { $0.ssidIndex == 2 })
        let updateResult = try await vm.updateWifiCredentials(config: cfg, newSsid: "DroppedSSID", newPassword: "NewPassword123")
        XCTAssertTrue(updateResult.connectionDropped)
        XCTAssertFalse(vm.isConnected)
        XCTAssertTrue(vm.isConnectionFailure)
        XCTAssertTrue(vm.actionMessage?.contains("Rejoin \"DroppedSSID\"") == true)
    }

    func testSetRadioRefusesLastEnabledRadio() async {
        let transport = FakeTransport()
        transport.on("/index.asp", Fixtures.indexPage)
        transport.on("/asp/GetRandCount.asp", Fixtures.token)
        transport.on("/html/ssmp/common/GetRandToken.asp", Fixtures.token)
        transport.on("/login.cgi", Fixtures.loginOk)
        transport.on("/html/amp/common/wlan_list.asp", Fixtures.gnmtnWlanList(radio1: true, radio2: false))

        let client = HuaweiOntClient(
            credentials: .init(host: "192.168.100.1", username: "admin", password: "secret"),
            transport: transport
        )
        do {
            _ = try await client.setRadio(1, enabled: false)
            XCTFail("Expected lastRadio error")
        } catch let error as OntError {
            XCTAssertEqual(error, .lastRadio)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertFalse(transport.paths().contains("/html/amp/wlanbasic/set.cgi"))
    }
}

private final class DropOnPathTransport: OntTransport, @unchecked Sendable {
    private let delegate = FakeTransport()
    private let dropPrefix: String
    private let trigger: String?
    private var isDropping: Bool

    /// Drops requests to `dropPrefix`, either always or once a request to `trigger` has been sent.
    init(dropPrefix: String, after trigger: String? = nil) {
        self.dropPrefix = dropPrefix
        self.trigger = trigger
        self.isDropping = trigger == nil
    }

    func on(_ prefix: String, _ reply: String) {
        delegate.on(prefix, reply)
    }

    func send(_ request: OntRequest, host: String) async throws -> String {
        if isDropping, request.path.hasPrefix(dropPrefix) {
            throw URLError(.networkConnectionLost)
        }
        if let trigger, request.path.hasPrefix(trigger) { isDropping = true }
        return try await delegate.send(request, host: host)
    }

    func resetSession(host: String) async {
        await delegate.resetSession(host: host)
    }
}
