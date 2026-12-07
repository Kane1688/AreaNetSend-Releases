use std::io;

#[cfg(windows)]
use std::{
    ffi::c_void,
    os::windows::io::{AsRawHandle, FromRawHandle, OwnedHandle},
    sync::Mutex,
};

#[derive(Default)]
pub(crate) struct PowerLease {
    #[cfg(windows)]
    request: Mutex<Option<OwnedHandle>>,
}

impl PowerLease {
    #[cfg(windows)]
    pub(crate) fn set_active(&self, active: bool) -> io::Result<()> {
        let mut request = self.request.lock().map_err(|_| io::Error::other("Power request lock unavailable"))?;
        if active && request.is_none() {
            let reason: Vec<u16> = "NetAreaSend file transfer".encode_utf16().chain([0]).collect();
            let context = ReasonContext {
                version: 0,
                flags: POWER_REQUEST_CONTEXT_SIMPLE_STRING,
                reason: Reason { simple: reason.as_ptr() },
            };
            // PowerCreateRequest reads the reason during this call and returns an owned handle.
            let handle = unsafe { PowerCreateRequest(&context) };
            if handle.is_null() || handle as isize == -1 {
                return Err(io::Error::last_os_error());
            }
            let handle = unsafe { OwnedHandle::from_raw_handle(handle) };
            if unsafe { PowerSetRequest(handle.as_raw_handle(), POWER_REQUEST_SYSTEM_REQUIRED) } == 0 {
                return Err(io::Error::last_os_error());
            }
            *request = Some(handle);
        } else if !active {
            if let Some(handle) = request.take() {
                if unsafe { PowerClearRequest(handle.as_raw_handle(), POWER_REQUEST_SYSTEM_REQUIRED) } == 0 {
                    return Err(io::Error::last_os_error());
                }
            }
        }
        Ok(())
    }

    #[cfg(not(windows))]
    pub(crate) fn set_active(&self, _active: bool) -> io::Result<()> {
        Ok(())
    }
}

#[cfg(windows)]
const POWER_REQUEST_CONTEXT_SIMPLE_STRING: u32 = 1;
#[cfg(windows)]
const POWER_REQUEST_SYSTEM_REQUIRED: i32 = 1;

#[cfg(windows)]
#[repr(C)]
struct ReasonContext {
    version: u32,
    flags: u32,
    reason: Reason,
}

#[cfg(windows)]
#[repr(C)]
union Reason {
    simple: *const u16,
    detailed: DetailedReason,
}

#[cfg(windows)]
#[derive(Clone, Copy)]
#[repr(C)]
struct DetailedReason {
    module: *mut c_void,
    reason_id: u32,
    string_count: u32,
    strings: *const *const u16,
}

#[cfg(windows)]
#[link(name = "kernel32")]
extern "system" {
    fn PowerCreateRequest(context: *const ReasonContext) -> *mut c_void;
    fn PowerSetRequest(request: *mut c_void, request_type: i32) -> i32;
    fn PowerClearRequest(request: *mut c_void, request_type: i32) -> i32;
}
