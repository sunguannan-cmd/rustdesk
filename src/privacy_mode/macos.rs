use super::{PrivacyMode, PrivacyModeState};
use hbb_common::{anyhow::anyhow, config::Config, ResultType};
use std::ffi::CString;

/// 本机设置里配置的隐私页背景图路径；未配置时保持原来的纯黑行为。
pub const OPTION_OVERLAY_IMAGE: &str = "privacy-overlay-image";

/// 第二档实现：全屏隐私页（可显示自定义画面），与纯黑并列供主控端选择。
pub const PRIVACY_MODE_IMPL_OVERLAY: &str = "privacy_mode_impl_macos_privacy_page";

extern "C" {
    fn MacSetPrivacyModeEx(on: bool, overlay: bool) -> bool;
    fn MacSetPrivacyOverlayImage(path: *const std::os::raw::c_char);
}

pub const PRIVACY_MODE_IMPL: &str = "privacy_mode_impl_macos";

pub struct PrivacyModeImpl {
    impl_key: String,
    conn_id: i32,
    overlay: bool,
}

impl PrivacyModeImpl {
    pub fn new(impl_key: &str) -> Self {
        let path = Config::get_option(OPTION_OVERLAY_IMAGE);
        if !path.trim().is_empty() {
            if let Ok(c_path) = CString::new(path) {
                unsafe { MacSetPrivacyOverlayImage(c_path.as_ptr()) };
            }
        }
        Self {
            overlay: impl_key == PRIVACY_MODE_IMPL_OVERLAY,
            impl_key: impl_key.to_owned(),
            conn_id: 0,
        }
    }
}

impl PrivacyMode for PrivacyModeImpl {
    fn is_async_privacy_mode(&self) -> bool {
        false
    }

    fn init(&self) -> ResultType<()> {
        Ok(())
    }

    fn clear(&mut self) {
        unsafe {
            MacSetPrivacyModeEx(false, self.overlay);
        }
        self.conn_id = 0;
    }

    fn turn_on_privacy(&mut self, conn_id: i32) -> ResultType<bool> {
        if self.check_on_conn_id(conn_id)? {
            return Ok(true);
        }
        let success = unsafe { MacSetPrivacyModeEx(true, self.overlay) };
        if !success {
            return Err(anyhow!("Failed to turn on privacy mode"));
        }
        self.conn_id = conn_id;
        Ok(true)
    }

    fn turn_off_privacy(&mut self, conn_id: i32, _state: Option<PrivacyModeState>) -> ResultType<()> {
        // Note: The `_state` parameter is intentionally ignored on macOS.
        // On Windows, it's used to notify the connection manager about privacy mode state changes
        // (see win_topmost_window.rs). macOS currently has a simpler single-mode implementation
        // without the need for such cross-component state synchronization.
        self.check_off_conn_id(conn_id)?;
        let success = unsafe { MacSetPrivacyModeEx(false, self.overlay) };
        if !success {
            return Err(anyhow!("Failed to turn off privacy mode"));
        }
        self.conn_id = 0;
        Ok(())
    }

    fn pre_conn_id(&self) -> i32 {
        self.conn_id
    }

    fn get_impl_key(&self) -> &str {
        &self.impl_key
    }
}

impl Drop for PrivacyModeImpl {
    fn drop(&mut self) {
        // Use the same cleanup logic as other code paths to keep conn_id consistent
        // and ensure all cleanup is centralized in one place.
        self.clear();
    }
}

/// Most closes lock before the connection loop turns privacy mode off, and a lock shortcut
/// injected while the tap and the blackout are torn down can be lost (#15875).
pub fn turn_off_before_lock(conn_id: i32) {
    if super::get_privacy_mode_conn_id() == Some(conn_id) {
        if let Some(Err(e)) = super::turn_off_privacy(conn_id, None) {
            hbb_common::log::error!("Failed to turn off privacy mode before locking: {}", e);
        }
    }
}
