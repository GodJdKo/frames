//! Bluetooth LE for Frames sync on Windows (docs/sync.md, "Bluetooth"). Electron can't be a GATT server,
//! so the app runs this helper and talks to it with one JSON object per line.
//!
//! The app sends:
//! - `{"cmd":"start","id","name"}`: advertise the Frames service and look for other devices;
//! - `{"cmd":"connect","link","device"}`: open a link to a device seen nearby (`link` chosen by the app, below 2^30);
//! - `{"cmd":"send","link","data"}`: bytes, base64, in order;
//! - `{"cmd":"close","link"}`.
//!
//! The helper answers:
//! - `{"ev":"ready"}` or `{"ev":"off","reason"}`;
//! - `{"ev":"seen","id","name"}` each time a device is heard (at most every 2 s per device);
//! - `{"ev":"incoming","link"}`: a device connected to this one (`link` from 2^30 up);
//! - `{"ev":"open","link"}`, `{"ev":"data","link","data"}`, `{"ev":"closed","link"}`.
//!
//! The bytes are the channel's own stream, already encrypted by the app: this helper only carries them.

use std::io::Write;
use std::sync::Mutex;

#[cfg(windows)]
mod ble;

static OUT: Mutex<()> = Mutex::new(());

/// Writes one event line for the app.
pub fn emit(event: serde_json::Value) {
    let _lock = OUT.lock();
    let mut out = std::io::stdout().lock();
    let _ = writeln!(out, "{event}");
    let _ = out.flush();
}

#[cfg(windows)]
fn main() {
    ble::run();
}

#[cfg(not(windows))]
fn main() {
    emit(serde_json::json!({ "ev": "off", "reason": "unsupported" }));
}
