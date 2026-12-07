use serde_json::{json, Value};
use std::{path::{Path, PathBuf}, sync::Mutex};

type Error = Box<dyn std::error::Error>;

#[derive(Default)]
pub(crate) struct ClipboardWrite {
    request: Mutex<Option<String>>,
    // X11 selection ownership lasts as long as the clipboard connection.
    #[cfg(not(target_os = "macos"))]
    board: Mutex<Option<arboard::Clipboard>>,
}

enum Item {
    Text(String, bool),
    Image(PathBuf),
    File(PathBuf),
}

fn published_path(item: &Value) -> Result<PathBuf, Error> {
    let path = Path::new(item["path"].as_str().ok_or("Missing published path")?);
    if !path.is_absolute() || !std::fs::symlink_metadata(path)?.is_file() { return Err("Invalid published file".into()); }
    Ok(path.to_owned())
}

fn parse_item(item: &Value) -> Result<Item, Error> {
    match item["kind"].as_str() {
        Some(kind @ ("text" | "url")) => {
            let text = match item["text"].as_str() {
                Some(text) => text.to_owned(),
                None => std::fs::read_to_string(published_path(item)?)?,
            };
            Ok(Item::Text(text, kind == "url"))
        }
        Some("image") => Ok(Item::Image(published_path(item)?)),
        Some("file") => Ok(Item::File(published_path(item)?)),
        _ => Err("Unknown clipboard item".into()),
    }
}

impl ClipboardWrite {
    pub(crate) fn observe(&self, command: &str, data: &Value) {
        let Some(id) = data["requestId"].as_str().filter(|id| !id.is_empty()) else { return };
        match command {
            "writeClipboardItems" => *self.request.lock().unwrap() = Some(id.to_owned()),
            "cancelClipboardWrite" => {
                let mut request = self.request.lock().unwrap();
                if request.as_deref() == Some(id) { request.take(); }
            }
            _ => {}
        }
    }

    pub(crate) fn stop(&self) { self.request.lock().unwrap().take(); }

    pub(crate) fn write(&self, _app: &tauri::AppHandle, data: &Value) -> Value {
        let result = (|| -> Result<(), Error> {
            let id = data["requestId"].as_str().ok_or("Missing clipboard request")?;
            let raw = data["items"].as_array().filter(|items| !items.is_empty()).ok_or("Missing clipboard items")?;
            #[cfg(all(target_os = "macos", feature = "mac-app-store"))]
            let _scopes: Vec<_> = {
                use tauri::Manager;
                let folders = _app.state::<crate::mac_sandbox::Folders>();
                raw.iter().filter_map(|item| item["path"].as_str()).filter_map(|path| folders.access(Path::new(path))).collect()
            };
            let items = raw.iter().map(parse_item).collect::<Result<Vec<_>, _>>()?;
            #[cfg(target_os = "macos")]
            return mac::write(self, id, &items, &objc2_app_kit::NSPasteboard::generalPasteboard());
            #[cfg(not(target_os = "macos"))]
            return self.write_portable(id, &items);
        })();
        match result {
            Ok(()) => json!({"ok":true}),
            Err(_) => json!({"ok":false,"code":"clipboard_write_failed"}),
        }
    }

    fn commit(&self, id: &str, write: impl FnOnce() -> Result<(), Error>) -> Result<(), Error> {
        let mut request = self.request.lock().unwrap();
        if request.as_deref() != Some(id) { return Err("Clipboard request expired".into()); }
        request.take();
        write()
    }

    #[cfg(not(target_os = "macos"))]
    fn write_portable(&self, id: &str, items: &[Item]) -> Result<(), Error> {
        enum Content { Text(String), Files(Vec<PathBuf>), Image(arboard::ImageData<'static>) }
        let content = if items.iter().all(|item| matches!(item, Item::Text(..))) {
            Content::Text(items.iter().filter_map(|item| match item { Item::Text(value, _) => Some(value.as_str()), _ => None }).collect::<Vec<_>>().join("\n"))
        } else if items.iter().all(|item| matches!(item, Item::File(_))) {
            Content::Files(items.iter().filter_map(|item| match item { Item::File(path) => Some(path.clone()), _ => None }).collect())
        } else if let [Item::Image(path)] = items {
            let rgba = image::ImageReader::open(path)?.with_guessed_format()?.decode()?.into_rgba8();
            Content::Image(arboard::ImageData { width: rgba.width() as usize, height: rgba.height() as usize, bytes: rgba.into_raw().into() })
        } else {
            return Err("This clipboard cannot represent this combination of items".into());
        };
        self.commit(id, || {
            let mut board = self.board.lock().unwrap();
            if board.is_none() { *board = Some(arboard::Clipboard::new()?); }
            let board = board.as_mut().unwrap();
            match content {
                Content::Text(value) => board.set_text(value)?,
                Content::Files(files) => board.set().file_list(&files)?,
                Content::Image(image) => board.set_image(image)?,
            }
            Ok(())
        })
    }
}

#[cfg(target_os = "macos")]
pub(crate) use mac::read as read_mac;

#[cfg(target_os = "macos")]
mod mac {
    use super::*;
    use objc2::{rc::Retained, runtime::ProtocolObject, AnyThread};
    use objc2_app_kit::{NSBitmapImageRep, NSBitmapImageFileType, NSImage, NSPasteboard, NSPasteboardItem, NSPasteboardTypeFileURL,
        NSPasteboardTypePNG, NSPasteboardTypeString, NSPasteboardTypeTIFF, NSPasteboardTypeURL, NSPasteboardWriting};
    use objc2_foundation::{NSArray, NSDictionary, NSString};

    pub(crate) fn read(board: &NSPasteboard, profile: &Path) -> Result<Value, Error> {
        let mut items = Vec::new();
        let mut images = None;
        let change = board.changeCount();
        for entry in board.pasteboardItems().iter().flat_map(|entries| entries.iter()) {
            let item = if let Some(url) = entry.stringForType(unsafe { NSPasteboardTypeFileURL }) {
                let path = url::Url::parse(&url.to_string())?.to_file_path().map_err(|_| "Invalid clipboard file URL")?;
                json!({"kind":"file","path":path})
            } else if let Some(url) = entry.stringForType(unsafe { NSPasteboardTypeURL }) {
                json!({"kind":"url","text":url.to_string()})
            } else if let Some(image) = entry.dataForType(unsafe { NSPasteboardTypePNG }).or_else(|| {
                let tiff = entry.dataForType(unsafe { NSPasteboardTypeTIFF })?;
                let bitmap = NSBitmapImageRep::imageRepWithData(&tiff)?;
                // The empty dictionary supplies no optional encoding properties.
                unsafe { bitmap.representationUsingType_properties(NSBitmapImageFileType::PNG, &NSDictionary::new()) }
            }) {
                if images.is_none() {
                    let cache = profile.join("cache").join("outgoing-clipboard");
                    std::fs::create_dir_all(&cache)?;
                    images = Some(tempfile::tempdir_in(cache)?);
                }
                let path = images.as_ref().unwrap().path().join(format!("Clipboard-{}.png", items.len() + 1));
                std::fs::write(&path, image.to_vec())?;
                json!({"kind":"image","path":path})
            } else if let Some(text) = entry.stringForType(unsafe { NSPasteboardTypeString }) {
                json!({"kind":"text","text":text.to_string()})
            } else {
                return Ok(json!({"ok":false,"code":"clipboard_unavailable"}));
            };
            items.push(item);
        }
        if board.changeCount() != change { return Err("Clipboard changed while reading".into()); }
        if items.is_empty() { return Ok(json!({"ok":false,"code":"clipboard_empty"})); }
        if let Some(cache) = images { let _ = cache.keep(); }
        Ok(json!({"ok":true,"items":items}))
    }

    pub(super) fn write(owner: &ClipboardWrite, id: &str, items: &[Item], board: &NSPasteboard) -> Result<(), Error> {
        let mut prepared: Vec<Retained<ProtocolObject<dyn NSPasteboardWriting>>> = Vec::with_capacity(items.len());
        for item in items {
            let entry = NSPasteboardItem::new();
            let ok = match item {
                Item::Text(text, url) => {
                    let value = NSString::from_str(text);
                    entry.setString_forType(&value, unsafe { NSPasteboardTypeString }) &&
                        (!url || entry.setString_forType(&value, unsafe { NSPasteboardTypeURL }))
                }
                Item::File(path) => {
                    let url = url::Url::from_file_path(path).map_err(|_| "Invalid file URL")?;
                    entry.setString_forType(&NSString::from_str(url.as_str()), unsafe { NSPasteboardTypeFileURL })
                }
                Item::Image(path) => {
                    let path = NSString::from_str(path.to_str().ok_or("Invalid image path")?);
                    let image = NSImage::initWithContentsOfFile(NSImage::alloc(), &path).ok_or("Unsupported image")?;
                    let tiff = image.TIFFRepresentation().ok_or("Could not decode image")?;
                    entry.setData_forType(&tiff, unsafe { NSPasteboardTypeTIFF })
                }
            };
            if !ok { return Err("Could not prepare clipboard item".into()); }
            prepared.push(ProtocolObject::from_retained(entry));
        }
        let objects = NSArray::from_retained_slice(&prepared);
        owner.commit(id, || {
            board.clearContents();
            if board.writeObjects(&objects) { Ok(()) } else { Err("Could not publish clipboard items".into()) }
        })
    }

    #[cfg(test)]
    #[test]
    fn named_clipboard_preserves_types_order_and_ignores_superseded_writes() -> Result<(), Error> {
        let board = NSPasteboard::pasteboardWithUniqueName();
        let owner = ClipboardWrite::default();
        let profile = tempfile::tempdir()?;
        let directory = profile.path().canonicalize()?;
        let path = directory.join("Copied file 文.txt");
        std::fs::write(&path, "file contents")?;
        let image = directory.join("fixture.png");
        let mut png = png::Encoder::new(std::fs::File::create(&image)?, 1, 1);
        png.set_color(png::ColorType::Rgba);
        png.set_depth(png::BitDepth::Eight);
        let mut writer = png.write_header()?;
        writer.write_image_data(&[12, 34, 56, 255])?;
        writer.finish()?;
        let entries = vec![Item::Text("第一行\n第二行 ".into(), false), Item::Image(image), Item::File(path.clone()),
            Item::Text("https://example.org/a".into(), true)];
        owner.observe("writeClipboardItems", &json!({"requestId":"live"}));
        write(&owner, "live", &entries, &board)?;
        let count = board.changeCount();
        owner.observe("writeClipboardItems", &json!({"requestId":"cancelled"}));
        owner.observe("cancelClipboardWrite", &json!({"requestId":"cancelled"}));
        assert!(write(&owner, "cancelled", &[Item::Text("late".into(), false)], &board).is_err());
        owner.observe("writeClipboardItems", &json!({"requestId":"broken"}));
        assert!(write(&owner, "broken", &[Item::Image(path.clone())], &board).is_err());
        assert_eq!(count, board.changeCount());
        let result = read(&board, &directory)?;
        let items = result["items"].as_array().unwrap();
        assert_eq!(items[0], json!({"kind":"text","text":"第一行\n第二行 "}));
        assert_eq!(items[1]["kind"], "image");
        let decoded = png::Decoder::new(std::io::BufReader::new(std::fs::File::open(items[1]["path"].as_str().unwrap())?)).read_info()?;
        assert_eq!((decoded.info().width, decoded.info().height), (1, 1));
        assert_eq!(items[2], json!({"kind":"file","path":path}));
        assert_eq!(items[3], json!({"kind":"url","text":"https://example.org/a"}));
        Ok(())
    }
}
