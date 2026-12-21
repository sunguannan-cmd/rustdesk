use std::{
    collections::HashMap,
    iter::FromIterator,
    sync::{Arc, Mutex},
};

use sciter::Value;

use hbb_common::{
    allow_err,
    config::{LocalConfig, PeerConfig},
    log,
};

#[cfg(not(feature = "flutter"))]
use crate::ui_session_interface::Session;
use crate::{common::get_app_name, ipc, ui_interface::*};

mod cm;
#[cfg(feature = "inline")]
pub mod inline;
pub mod remote;

#[allow(dead_code)]
type Status = (i32, bool, i64, String);

lazy_static::lazy_static! {
    // stupid workaround for https://sciter.com/forums/topic/crash-on-latest-tis-mac-sdk-sometimes/
    static ref STUPID_VALUES: Mutex<Vec<Arc<Vec<Value>>>> = Default::default();
}

#[cfg(not(feature = "flutter"))]
lazy_static::lazy_static! {
    pub static ref CUR_SESSION: Arc<Mutex<Option<Session<remote::SciterHandler>>>> = Default::default();
}

struct UIHostHandler;

pub fn start(args: &mut [String]) {
    #[cfg(target_os = "macos")]
    crate::platform::delegate::show_dock();
    #[cfg(all(target_os = "linux", feature = "inline"))]
    {
        let app_dir = std::env::var("APPDIR").unwrap_or("".to_string());
        let mut so_path = "/usr/share/rustdesk/libsciter-gtk.so".to_owned();
        for (prefix, dir) in [
            ("", "/usr"),
            ("", "/app"),
            (&app_dir, "/usr"),
            (&app_dir, "/app"),
        ]
        .iter()
        {
            let path = format!("{prefix}{dir}/share/rustdesk/libsciter-gtk.so");
            if std::path::Path::new(&path).exists() {
                so_path = path;
                break;
            }
        }
        sciter::set_library(&so_path).ok();
    }
    #[cfg(windows)]
    // Check if there is a sciter.dll nearby.
    if let Ok(exe) = std::env::current_exe() {
        if let Some(parent) = exe.parent() {
            let sciter_dll_path = parent.join("sciter.dll");
            if sciter_dll_path.exists() {
                // Try to set the sciter dll.
                let p = sciter_dll_path.to_string_lossy().to_string();
                log::debug!("Found dll:{}, \n {:?}", p, sciter::set_library(&p));
            }
        }
    }
    // https://github.com/c-smile/sciter-sdk/blob/master/include/sciter-x-types.h
    // https://github.com/rustdesk/rustdesk/issues/132#issuecomment-886069737
    #[cfg(windows)]
    allow_err!(sciter::set_options(sciter::RuntimeOptions::GfxLayer(
        sciter::GFX_LAYER::WARP
    )));
    use sciter::SCRIPT_RUNTIME_FEATURES::*;
    allow_err!(sciter::set_options(sciter::RuntimeOptions::ScriptFeatures(
        ALLOW_FILE_IO as u8 | ALLOW_SOCKET_IO as u8 | ALLOW_EVAL as u8 | ALLOW_SYSINFO as u8
    )));
    let mut frame = sciter::WindowBuilder::main_window().create();
    #[cfg(windows)]
    allow_err!(sciter::set_options(sciter::RuntimeOptions::UxTheming(true)));
    frame.set_title(&crate::get_app_name());
    #[cfg(target_os = "macos")]
    crate::platform::delegate::make_menubar(frame.get_host(), args.is_empty());
    #[cfg(windows)]
    crate::platform::try_set_window_foreground(frame.get_hwnd() as _);
    let page;
    if args.len() > 1 && args[0] == "--play" {
        args[0] = "--connect".to_owned();
        let path: std::path::PathBuf = (&args[1]).into();
        let id = path
            .file_stem()
            .map(|p| p.to_str().unwrap_or(""))
            .unwrap_or("")
            .to_owned();
        args[1] = id;
    }
    if args.is_empty() {
        std::thread::spawn(move || check_zombie());
        crate::common::check_software_update();
        frame.event_handler(UI {});
        frame.sciter_handler(UIHostHandler {});
        page = "index.html";
        // Start pulse audio local server.
        #[cfg(target_os = "linux")]
        std::thread::spawn(crate::ipc::start_pa);
    } else if args[0] == "--install" {
        frame.event_handler(UI {});
        frame.sciter_handler(UIHostHandler {});
        page = "install.html";
    } else if args[0] == "--cm" {
        frame.register_behavior("connection-manager", move || {
            Box::new(cm::SciterConnectionManager::new())
        });
        page = "cm.html";
        *cm::HIDE_CM.lock().unwrap() = crate::ipc::get_config("hide_cm")
            .ok()
            .flatten()
            .unwrap_or_default()
            == "true";
    } else if (args[0] == "--connect"
        || args[0] == "--file-transfer"
        || args[0] == "--port-forward"
        || args[0] == "--rdp")
        && args.len() > 1
    {
        #[cfg(windows)]
        {
            let hw = frame.get_host().get_hwnd();
            crate::platform::windows::enable_lowlevel_keyboard(hw as _);
        }
        let mut iter = args.iter();
        let Some(cmd) = iter.next() else {
            log::error!("Failed to get cmd arg");
            return;
        };
        let cmd = cmd.to_owned();
        let Some(id) = iter.next() else {
            log::error!("Failed to get id arg");
            return;
        };
        let id = id.to_owned();
        let pass = iter.next().unwrap_or(&"".to_owned()).clone();
        let args: Vec<String> = iter.map(|x| x.clone()).collect();
        frame.set_title(&id);
        frame.register_behavior("native-remote", move || {
            let handler =
                remote::SciterSession::new(cmd.clone(), id.clone(), pass.clone(), args.clone());
            #[cfg(not(feature = "flutter"))]
            {
                *CUR_SESSION.lock().unwrap() = Some(handler.inner());
            }
            Box::new(handler)
        });
        page = "remote.html";
    } else {
        log::error!("Wrong command: {:?}", args);
        return;
    }
    #[cfg(feature = "inline")]
    {
        let html = if page == "index.html" {
            inline::get_index()
        } else if page == "cm.html" {
            inline::get_cm()
        } else if page == "install.html" {
            inline::get_install()
        } else {
            inline::get_remote()
        };
        frame.load_html(html.as_bytes(), Some(page));
    }
    #[cfg(not(feature = "inline"))]
    frame.load_file(&format!(
        "file://{}/src/ui/{}",
        std::env::current_dir()
            .map(|c| c.display().to_string())
            .unwrap_or("".to_owned()),
        page
    ));
    let hide_cm = *cm::HIDE_CM.lock().unwrap();
    if !args.is_empty() && args[0] == "--cm" && hide_cm {
        // run_app calls expand(show) + run_loop, we use collapse(hide) + run_loop instead to create a hidden window
        frame.collapse(true);
        frame.run_loop();
        return;
    }
    frame.run_app();
}

struct UI {}

impl UI {
    fn recent_sessions_updated(&self) -> bool {
        recent_sessions_updated()
    }

    fn get_id(&self) -> String {
        ipc::get_id()
    }

    fn temporary_password(&mut self) -> String {
        temporary_password()
    }

    fn update_temporary_password(&self) {
        update_temporary_password()
    }

    fn set_permanent_password(&self, password: String) {
        let _ = set_permanent_password_with_result(password);
    }

    fn is_local_permanent_password_set(&self) -> bool {
        is_local_permanent_password_set()
    }

    fn is_permanent_password_set(&self) -> bool {
        is_permanent_password_set()
    }

    fn get_remote_id(&mut self) -> String {
        LocalConfig::get_remote_id()
    }

    fn set_remote_id(&mut self, id: String) {
        LocalConfig::set_remote_id(&id);
    }

    fn goto_install(&mut self) {
        goto_install();
    }

    fn install_me(&mut self, _options: String, _path: String) {
        install_me(_options, _path, false, false);
    }

    fn update_me(&self, _path: String) {
        update_me(_path);
    }

    fn run_without_install(&self) {
        run_without_install();
    }

    fn show_run_without_install(&self) -> bool {
        show_run_without_install()
    }

    fn get_license(&self) -> String {
        get_license()
    }

    fn get_option(&self, key: String) -> String {
        get_option(key)
    }

    fn get_local_option(&self, key: String) -> String {
        get_local_option(key)
    }

    fn set_local_option(&self, key: String, value: String) {
        set_local_option(key, value);
    }

    fn peer_has_password(&self, id: String) -> bool {
        peer_has_password(id)
    }

    fn forget_password(&self, id: String) {
        forget_password(id)
    }

    fn get_peer_option(&self, id: String, name: String) -> String {
        get_peer_option(id, name)
    }

    fn set_peer_option(&self, id: String, name: String, value: String) {
        set_peer_option(id, name, value)
    }

    fn using_public_server(&self) -> bool {
        crate::using_public_server()
    }

    fn is_incoming_only(&self) -> bool {
        hbb_common::config::is_incoming_only()
    }

    pub fn is_outgoing_only(&self) -> bool {
        hbb_common::config::is_outgoing_only()
    }

    pub fn is_custom_client(&self) -> bool {
        crate::common::is_custom_client()
    }

    pub fn is_disable_settings(&self) -> bool {
        hbb_common::config::is_disable_settings()
    }

    pub fn is_disable_account(&self) -> bool {
        hbb_common::config::is_disable_account()
    }

    pub fn is_disable_installation(&self) -> bool {
        hbb_common::config::is_disable_installation()
    }

    pub fn is_disable_ab(&self) -> bool {
        hbb_common::config::is_disable_ab()
    }

    fn get_options(&self) -> Value {
        let hashmap: HashMap<String, String> =
            serde_json::from_str(&get_options()).unwrap_or_default();
        let mut m = Value::map();
        for (k, v) in hashmap {
            m.set_item(k, v);
        }
        m
    }

    fn test_if_valid_server(&self, host: String, test_with_proxy: bool) -> String {
        test_if_valid_server(host, test_with_proxy)
    }

    fn get_sound_inputs(&self) -> Value {
        Value::from_iter(get_sound_inputs())
    }

    fn set_options(&self, v: Value) {
        let mut m = HashMap::new();
        for (k, v) in v.items() {
            if let Some(k) = k.as_string() {
                if let Some(v) = v.as_string() {
                    if !v.is_empty() {
                        m.insert(k, v);
                    }
                }
            }
        }
        set_options(m);
    }

    fn set_option(&self, key: String, value: String) {
        set_option(key, value);
    }

    fn install_path(&mut self) -> String {
        install_path()
    }

    fn install_options(&self) -> String {
        install_options()
    }

    fn get_socks(&self) -> Value {
        Value::from_iter(get_socks())
    }

    fn set_socks(&self, proxy: String, username: String, password: String) {
        set_socks(proxy, username, password)
    }

    fn is_installed(&self) -> bool {
        is_installed()
    }

    fn get_supported_privacy_mode_impls(&self) -> String {
        serde_json::to_string(&crate::privacy_mode::get_supported_privacy_mode_impl())
            .unwrap_or_default()
    }

    fn is_root(&self) -> bool {
        is_root()
    }

    fn is_release(&self) -> bool {
        #[cfg(not(debug_assertions))]
        return true;
        #[cfg(debug_assertions)]
        return false;
    }

    fn is_share_rdp(&self) -> bool {
        is_share_rdp()
    }

    fn set_share_rdp(&self, _enable: bool) {
        set_share_rdp(_enable);
    }

    fn is_installed_lower_version(&self) -> bool {
        is_installed_lower_version()
    }

    fn closing(&mut self, x: i32, y: i32, w: i32, h: i32) {
        crate::server::input_service::fix_key_down_timeout_at_exit();
        LocalConfig::set_size(x, y, w, h);
    }

    fn get_size(&mut self) -> Value {
        let s = LocalConfig::get_size();
        let mut v = Vec::new();
        v.push(s.0);
        v.push(s.1);
        v.push(s.2);
        v.push(s.3);
        Value::from_iter(v)
    }

    fn get_mouse_time(&self) -> f64 {
        get_mouse_time()
    }

    fn check_mouse_time(&self) {
        check_mouse_time()
    }

    fn get_connect_status(&mut self) -> Value {
        let mut v = Value::array(0);
        let x = get_connect_status();
        v.push(x.status_num);
        v.push(x.key_confirmed);
        v.push(x.id);
        v
    }

    #[inline]
    fn get_peer_value(id: String, p: PeerConfig) -> Value {
        let values = vec![
            id,
            p.info.username.clone(),
            p.info.hostname.clone(),
            p.info.platform.clone(),
            p.options.get("alias").unwrap_or(&"".to_owned()).to_owned(),
        ];
        Value::from_iter(values)
    }

    fn get_peer(&self, id: String) -> Value {
        let c = get_peer(id.clone());
        Self::get_peer_value(id, c)
    }

    fn get_fav(&self) -> Value {
        Value::from_iter(get_fav())
    }

    fn store_fav(&self, fav: Value) {
        let mut tmp = vec![];
        fav.values().for_each(|v| {
            if let Some(v) = v.as_string() {
                if !v.is_empty() {
                    tmp.push(v);
                }
            }
        });
        store_fav(tmp);
    }

    fn get_recent_sessions(&mut self) -> Value {
        // to-do: limit number of recent sessions, and remove old peer file
        let peers: Vec<Value> = PeerConfig::peers(None)
            .drain(..)
            .map(|p| Self::get_peer_value(p.0, p.2))
            .collect();
        Value::from_iter(peers)
    }

    fn get_icon(&mut self) -> String {
        get_icon()
    }

    fn remove_peer(&mut self, id: String) {
        PeerConfig::remove(&id);
    }

    fn remove_discovered(&mut self, id: String) {
        remove_discovered(id);
    }

    fn send_wol(&mut self, id: String) {
        crate::lan::send_wol(id)
    }

    fn new_remote(&mut self, id: String, remote_type: String, force_relay: bool) {
        new_remote(id, remote_type, force_relay)
    }

    fn is_process_trusted(&mut self, _prompt: bool) -> bool {
        is_process_trusted(_prompt)
    }

    fn is_can_screen_recording(&mut self, _prompt: bool) -> bool {
        is_can_screen_recording(_prompt)
    }

    fn is_installed_daemon(&mut self, _prompt: bool) -> bool {
        is_installed_daemon(_prompt)
    }

    fn get_error(&mut self) -> String {
        get_error()
    }

    fn is_login_wayland(&mut self) -> bool {
        is_login_wayland()
    }

    fn current_is_wayland(&mut self) -> bool {
        current_is_wayland()
    }

    fn get_software_update_url(&self) -> String {
        crate::SOFTWARE_UPDATE_URL.lock().unwrap().clone()
    }

    fn get_new_version(&self) -> String {
        get_new_version()
    }

    fn get_version(&self) -> String {
        get_version()
    }

    fn get_fingerprint(&self) -> String {
        get_fingerprint()
    }

    fn get_app_name(&self) -> String {
        get_app_name()
    }

    fn get_software_ext(&self) -> String {
        #[cfg(windows)]
        let p = "exe";
        #[cfg(target_os = "macos")]
        let p = "dmg";
        #[cfg(target_os = "linux")]
        let p = "deb";
        p.to_owned()
    }

    fn get_software_store_path(&self) -> String {
        let mut p = std::env::temp_dir();
        let name = crate::SOFTWARE_UPDATE_URL
            .lock()
            .unwrap()
            .split("/")
            .last()
            .map(|x| x.to_owned())
            .unwrap_or(crate::get_app_name());
        p.push(name);
        format!("{}.{}", p.to_string_lossy(), self.get_software_ext())
    }

    fn create_shortcut(&self, _id: String) {
        #[cfg(windows)]
        create_shortcut(_id)
    }

    fn discover(&self) {
        std::thread::spawn(move || {
            allow_err!(crate::lan::discover());
        });
    }

    fn get_lan_peers(&self) -> String {
        // let peers = get_lan_peers()
        //     .into_iter()
        //     .map(|mut peer| {
        //         (
        //             peer.remove("id").unwrap_or_default(),
        //             peer.remove("username").unwrap_or_default(),
        //             peer.remove("hostname").unwrap_or_default(),
        //             peer.remove("platform").unwrap_or_default(),
        //         )
        //     })
        //     .collect::<Vec<(String, String, String, String)>>();
        serde_json::to_string(&get_lan_peers()).unwrap_or_default()
    }

    fn get_uuid(&self) -> String {
        get_uuid()
    }

    fn open_url(&self, url: String) {
        #[cfg(windows)]
        let p = "explorer";
        #[cfg(target_os = "macos")]
        let p = "open";
        #[cfg(target_os = "linux")]
        let p = if std::path::Path::new("/usr/bin/firefox").exists() {
            "firefox"
        } else {
            "xdg-open"
        };
        allow_err!(std::process::Command::new(p).arg(url).spawn());
    }

    fn change_id(&self, id: String) {
        reset_async_job_status();
        let old_id = self.get_id();
        change_id_shared(id, old_id);
    }

    fn http_request(&self, url: String, method: String, body: Option<String>, header: String) {
        http_request(url, method, body, header)
    }

    fn post_request(&self, url: String, body: String, header: String) {
        post_request(url, body, header)
    }

    fn is_ok_change_id(&self) -> bool {
        hbb_common::machine_uid::get().is_ok()
    }

    fn get_async_job_status(&self) -> String {
        get_async_job_status()
    }

    fn get_http_status(&self, url: String) -> Option<String> {
        get_async_http_status(url)
    }

    fn t(&self, name: String) -> String {
        crate::client::translate(name)
    }

    fn is_xfce(&self) -> bool {
        crate::platform::is_xfce()
    }

    fn get_api_server(&self) -> String {
        get_api_server()
    }

    fn has_hwcodec(&self) -> bool {
        has_hwcodec()
    }

    fn has_vram(&self) -> bool {
        has_vram()
    }

    fn get_langs(&self) -> String {
        get_langs()
    }

    fn video_save_directory(&self, root: bool) -> String {
        video_save_directory(root)
    }

    fn handle_relay_id(&self, id: String) -> String {
        handle_relay_id(&id).to_owned()
    }

    fn get_login_device_info(&self) -> String {
        get_login_device_info_json()
    }

    fn support_remove_wallpaper(&self) -> bool {
        support_remove_wallpaper()
    }

    fn has_valid_2fa(&self) -> bool {
        has_valid_2fa()
    }

    fn generate2fa(&self) -> String {
        generate2fa()
    }

    pub fn verify2fa(&self, code: String) -> bool {
        verify2fa(code)
    }

    fn verify_login(&self, raw: String, id: String) -> bool {
        crate::verify_login(&raw, &id)
    }

    fn generate_2fa_img_src(&self, data: String) -> String {
        let v = qrcode_generator::to_png_to_vec(data, qrcode_generator::QrCodeEcc::Low, 128)
            .unwrap_or_default();
        let s = hbb_common::sodiumoxide::base64::encode(
            v,
            hbb_common::sodiumoxide::base64::Variant::Original,
        );
        format!("data:image/png;base64,{s}")
    }

    pub fn check_hwcodec(&self) {
        check_hwcodec()
    }

    fn is_option_fixed(&self, key: String) -> bool {
        crate::ui_interface::is_option_fixed(&key)
    }

    fn get_builtin_option(&self, key: String) -> String {
        crate::ui_interface::get_builtin_option(&key)
    }

    fn is_remote_modify_enabled_by_control_permissions(&self) -> String {
        match crate::ui_interface::is_remote_modify_enabled_by_control_permissions() {
            Some(true) => "true",
            Some(false) => "false",
            None => "",
        }
        .to_string()
    }
}

impl sciter::EventHandler for UI {
    sciter::dispatch_script_call! {
        fn t(String);
        fn get_api_server();
        fn is_xfce();
        fn using_public_server();
        fn is_custom_client();
        fn is_outgoing_only();
        fn is_incoming_only();
        fn is_disable_settings();
        fn is_disable_account();
        fn is_disable_installation();
        fn is_disable_ab();
        fn get_id();
        fn temporary_password();
        fn update_temporary_password();
        fn set_permanent_password(String);
        fn is_local_permanent_password_set();
        fn is_permanent_password_set();
        fn get_remote_id();
        fn set_remote_id(String);
        fn closing(i32, i32, i32, i32);
        fn get_size();
        fn new_remote(String, String, bool);
        fn send_wol(String);
        fn remove_peer(String);
        fn remove_discovered(String);
        fn get_connect_status();
        fn get_mouse_time();
        fn check_mouse_time();
        fn get_recent_sessions();
        fn get_peer(String);
        fn get_fav();
        fn store_fav(Value);
        fn recent_sessions_updated();
        fn get_icon();
        fn install_me(String, String);
        fn is_installed();
        fn get_supported_privacy_mode_impls();
        fn is_root();
        fn is_release();
        fn set_socks(String, String, String);
        fn get_socks();
        fn is_share_rdp();
        fn set_share_rdp(bool);
        fn is_installed_lower_version();
        fn install_path();
        fn install_options();
        fn goto_install();
        fn is_process_trusted(bool);
        fn is_can_screen_recording(bool);
        fn is_installed_daemon(bool);
        fn get_error();
        fn is_login_wayland();
        fn current_is_wayland();
        fn get_options();
        fn get_option(String);
        fn get_local_option(String);
        fn set_local_option(String, String);
        fn get_peer_option(String, String);
        fn peer_has_password(String);
        fn forget_password(String);
        fn set_peer_option(String, String, String);
        fn get_license();
        fn test_if_valid_server(String, bool);
        fn get_sound_inputs();
        fn set_options(Value);
        fn set_option(String, String);
        fn get_software_update_url();
        fn get_new_version();
        fn get_version();
        fn get_fingerprint();
        fn update_me(String);
        fn show_run_without_install();
        fn run_without_install();
        fn get_app_name();
        fn get_software_store_path();
        fn get_software_ext();
        fn open_url(String);
        fn change_id(String);
        fn get_async_job_status();
        fn post_request(String, String, String);
        fn is_ok_change_id();
        fn create_shortcut(String);
        fn discover();
        fn get_lan_peers();
        fn get_uuid();
        fn has_hwcodec();
        fn has_vram();
        fn get_langs();
        fn video_save_directory(bool);
        fn handle_relay_id(String);
        fn get_login_device_info();
        fn support_remove_wallpaper();
        fn has_valid_2fa();
        fn generate2fa();
        fn generate_2fa_img_src(String);
        fn verify2fa(String);
        fn check_hwcodec();
        fn verify_login(String, String);
        fn is_option_fixed(String);
        fn get_builtin_option(String);
        fn is_remote_modify_enabled_by_control_permissions();
    }
}

impl sciter::host::HostHandler for UIHostHandler {
    fn on_graphics_critical_failure(&mut self) {
        log::error!("Critical rendering error: e.g. DirectX gfx driver error. Most probably bad gfx drivers.");
    }
}

#[cfg(not(target_os = "linux"))]
fn get_sound_inputs() -> Vec<String> {
    let mut out = Vec::new();
    use cpal::traits::{DeviceTrait, HostTrait};
    let host = cpal::default_host();
    if let Ok(devices) = host.devices() {
        for device in devices {
            if device.default_input_config().is_err() {
                continue;
            }
            if let Ok(name) = device.name() {
                out.push(name);
            }
        }
    }
    out
}

#[cfg(target_os = "linux")]
fn get_sound_inputs() -> Vec<String> {
    crate::platform::linux::get_pa_sources()
        .drain(..)
        .map(|x| x.1)
        .collect()
}

// sacrifice some memory
pub fn value_crash_workaround(values: &[Value]) -> Arc<Vec<Value>> {
    let persist = Arc::new(values.to_vec());
    STUPID_VALUES.lock().unwrap().push(persist.clone());
    persist
}

pub fn get_icon() -> String {
    // 128x128
    #[cfg(target_os = "macos")]
    // 128x128 on 160x160 canvas, then shrink to 128, mac looks better with padding
    {
        "data:image/png;base64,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".into()
    }
    #[cfg(not(target_os = "macos"))] // 128x128 no padding
    {
        "data:image/png;base64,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".into()
    }
}
