use std::{
    ffi::c_void,
    io,
    panic::{catch_unwind, AssertUnwindSafe},
    ptr,
    sync::{
        atomic::{AtomicUsize, Ordering},
        Mutex,
    },
};

const DEVICE_NOTIFY_CALLBACK: u32 = 2;
const PBT_APMRESUMEAUTOMATIC: u32 = 0x12;

static NEXT_TOKEN: AtomicUsize = AtomicUsize::new(1);
static LISTENER: Mutex<Option<Listener>> = Mutex::new(None);

struct Listener {
    token: usize,
    on_resume: Box<dyn Fn() + Send + Sync>,
}

pub(crate) struct ResumeMonitor {
    registration: AtomicUsize,
    token: usize,
}

impl ResumeMonitor {
    pub(crate) fn start(on_resume: impl Fn() + Send + Sync + 'static) -> io::Result<Self> {
        let token = NEXT_TOKEN.fetch_add(1, Ordering::Relaxed);
        {
            let mut listener = LISTENER.lock().map_err(|_| io::Error::other("Power listener lock unavailable"))?;
            if listener.is_some() {
                return Err(io::Error::new(io::ErrorKind::AlreadyExists, "Power listener already registered"));
            }
            *listener = Some(Listener { token, on_resume: Box::new(on_resume) });
        }

        // Windows treats the callback context as opaque. It carries only a generation token.
        let parameters = SubscribeParameters { callback: on_power_notification, context: token as *mut c_void };
        let mut registration = ptr::null_mut();
        let status = unsafe { PowerRegisterSuspendResumeNotification(DEVICE_NOTIFY_CALLBACK, &parameters, &mut registration) };
        if status != 0 || registration.is_null() {
            clear_listener(token);
            return Err(if status != 0 { io::Error::from_raw_os_error(status as i32) }
                else { io::Error::other("Windows returned no power registration handle") });
        }
        Ok(Self { registration: AtomicUsize::new(registration as usize), token })
    }

    pub(crate) fn stop(&self) {
        let registration = self.registration.swap(0, Ordering::AcqRel);
        if registration == 0 { return; }
        clear_listener(self.token);
        unsafe { PowerUnregisterSuspendResumeNotification(registration as *mut c_void) };
    }
}

impl Drop for ResumeMonitor {
    fn drop(&mut self) { self.stop(); }
}

fn clear_listener(token: usize) {
    if let Ok(mut listener) = LISTENER.lock() {
        if listener.as_ref().is_some_and(|listener| listener.token == token) {
            *listener = None;
        }
    }
}

extern "system" fn on_power_notification(context: *mut c_void, event: u32, _: *mut c_void) -> u32 {
    if event == PBT_APMRESUMEAUTOMATIC {
        if let Ok(listener) = LISTENER.lock() {
            if let Some(listener) = listener.as_ref().filter(|listener| listener.token == context as usize) {
                // This callback only schedules the controller event. Keep it ordered with stop().
                let _ = catch_unwind(AssertUnwindSafe(|| (listener.on_resume)()));
            }
        }
    }
    0
}

#[repr(C)]
struct SubscribeParameters {
    callback: extern "system" fn(*mut c_void, u32, *mut c_void) -> u32,
    context: *mut c_void,
}

#[link(name = "powrprof")]
extern "system" {
    fn PowerRegisterSuspendResumeNotification(
        flags: u32,
        parameters: *const SubscribeParameters,
        registration: *mut *mut c_void,
    ) -> u32;
    fn PowerUnregisterSuspendResumeNotification(registration: *mut c_void) -> u32;
}
