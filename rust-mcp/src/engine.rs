use crate::json::Json;
use std::collections::BTreeMap;
use std::fs;
use std::path::Path;
use std::process::Command;

const JUNK_NAMES: &[&str] = &[
    "BulletS",
    "BulletM",
    "BulletL",
    "BulletS_Hole",
    "BulletM_Hole",
    "BulletL_Hole",
    "BloodPool",
    "BloodSplat",
    "__FxGoo",
    "README",
];

const HEAVY_BINARY_PROPS: &[&str] = &[
    "PhysicsData",
    "PhysicalConfigData",
    "SmoothGrid",
    "AttributesSerialize",
];

fn contains_ascii_icase(haystack: &[u8], needle_lower: &[u8]) -> bool {
    if needle_lower.is_empty() {
        return true;
    }
    if haystack.len() < needle_lower.len() {
        return false;
    }
    let first = needle_lower[0];
    let limit = haystack.len() - needle_lower.len();
    for i in 0..=limit {
        if haystack[i].to_ascii_lowercase() == first {
            let mut ok = true;
            for j in 1..needle_lower.len() {
                if haystack[i + j].to_ascii_lowercase() != needle_lower[j] {
                    ok = false;
                    break;
                }
            }
            if ok {
                return true;
            }
        }
    }
    false
}

pub fn search_scripts(dir: &str, query: &str, max_hits: usize) -> Json {
    use std::path::PathBuf;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::Mutex;

    let q_lower: Vec<u8> = query.bytes().map(|b| b.to_ascii_lowercase()).collect();
    let max_hits = max_hits.clamp(1, 200);
    let mut files: Vec<PathBuf> = Vec::new();

    fn collect(path: &Path, out: &mut Vec<PathBuf>) {
        let Ok(entries) = fs::read_dir(path) else {
            return;
        };
        for entry in entries.flatten() {
            let p = entry.path();
            if p.is_dir() {
                collect(&p, out);
            } else if let Some(ext) = p.extension().and_then(|e| e.to_str()) {
                if matches!(ext, "lua" | "luau" | "txt") {
                    out.push(p);
                }
            }
        }
    }
    collect(Path::new(dir), &mut files);
    let total_files = files.len();

    let next_idx = AtomicUsize::new(0);
    let hits: Mutex<Vec<Json>> = Mutex::new(Vec::new());
    let workers = std::thread::available_parallelism()
        .map(|n| n.get().clamp(2, 8))
        .unwrap_or(4);

    std::thread::scope(|s| {
        for _ in 0..workers {
            s.spawn(|| loop {
                if hits.lock().unwrap().len() >= max_hits {
                    break;
                }
                let idx = next_idx.fetch_add(1, Ordering::Relaxed);
                if idx >= files.len() {
                    break;
                }
                let p = &files[idx];
                if let Ok(bytes) = fs::read(p) {
                    if !contains_ascii_icase(&bytes, &q_lower) {
                        continue;
                    }
                    let text = String::from_utf8_lossy(&bytes);
                    for (line_idx, line) in text.lines().enumerate() {
                        if contains_ascii_icase(line.as_bytes(), &q_lower) {
                            let mut row = Json::obj();
                            row.insert("file", Json::Str(p.display().to_string()));
                            row.insert("line", Json::Num((line_idx + 1) as f64));
                            row.insert("text", Json::Str(line.trim().chars().take(160).collect()));
                            let mut guard = hits.lock().unwrap();
                            if guard.len() >= max_hits {
                                break;
                            }
                            guard.push(row);
                        }
                    }
                }
            });
        }
    });

    let found = hits.into_inner().unwrap();
    let mut out = Json::obj();
    out.insert("filesScanned", Json::Num(total_files as f64));
    out.insert("workers", Json::Num(workers as f64));
    out.insert("matchCount", Json::Num(found.len() as f64));
    out.insert("matches", Json::Arr(found));
    out
}

fn extract_tag<'a>(block: &'a str, open: &str, close: &str) -> Option<&'a str> {
    let start = block.find(open)?;
    let rest = &block[start + open.len()..];
    let end = rest.find(close)?;
    Some(&rest[..end])
}

pub fn audit_rbxmx(path: &str) -> Json {
    let Ok(raw) = fs::read_to_string(path) else {
        let mut e = Json::obj();
        e.insert("error", Json::Str(format!("Cannot read file: {}", path)));
        return e;
    };

    let mut classes: BTreeMap<String, usize> = BTreeMap::new();
    let mut remotes = Vec::new();
    let mut scripts = Vec::new();
    let mut min_pos = [f64::INFINITY; 3];
    let mut max_pos = [f64::NEG_INFINITY; 3];
    let mut has_pos = false;

    for chunk in raw.split("<Item class=\"").skip(1) {
        let Some(end) = chunk.find('"') else {
            continue;
        };
        let cls = &chunk[..end];
        *classes.entry(cls.to_string()).or_insert(0) += 1;

        if let Some(props) = extract_tag(chunk, "<Properties>", "</Properties>") {
            let name = extract_tag(props, "<string name=\"Name\">", "</string>").unwrap_or(cls);
            if matches!(
                cls,
                "RemoteEvent" | "RemoteFunction" | "UnreliableRemoteEvent"
            ) {
                remotes.push(Json::Str(format!("[{}] {}", cls, name)));
            } else if matches!(cls, "Script" | "LocalScript" | "ModuleScript") {
                scripts.push(Json::Str(format!("[{}] {}", cls, name)));
            }
            if let Some(cf) =
                extract_tag(props, "<CoordinateFrame name=\"CFrame\">", "</CoordinateFrame>")
            {
                if let (Some(xs), Some(ys), Some(zs)) = (
                    extract_tag(cf, "<X>", "</X>"),
                    extract_tag(cf, "<Y>", "</Y>"),
                    extract_tag(cf, "<Z>", "</Z>"),
                ) {
                    if let (Ok(x), Ok(y), Ok(z)) =
                        (xs.parse::<f64>(), ys.parse::<f64>(), zs.parse::<f64>())
                    {
                        if x.is_finite() && y.is_finite() && z.is_finite() {
                            has_pos = true;
                            let coords = [x, y, z];
                            for i in 0..3 {
                                if coords[i] < min_pos[i] {
                                    min_pos[i] = coords[i];
                                }
                                if coords[i] > max_pos[i] {
                                    max_pos[i] = coords[i];
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    let shadows_on = raw.matches("<bool name=\"CastShadow\">true</bool>").count();
    let shadows_off = raw.matches("<bool name=\"CastShadow\">false</bool>").count();
    let total_shadow = shadows_on + shadows_off;
    let off_pct = if total_shadow > 0 {
        (shadows_off as f64 / total_shadow as f64) * 100.0
    } else {
        100.0
    };

    let mut cls_obj = Json::obj();
    for (k, v) in classes {
        cls_obj.insert(k, Json::Num(v as f64));
    }

    let mut out = Json::obj();
    out.insert("path", Json::Str(path.to_string()));
    out.insert("sizeKB", Json::Num((raw.len() as f64) / 1024.0));
    out.insert("castShadowOn", Json::Num(shadows_on as f64));
    out.insert("castShadowOff", Json::Num(shadows_off as f64));
    out.insert("shadowOffPercent", Json::Num((off_pct * 10.0).round() / 10.0));
    out.insert("mobile60FpsPass", Json::Bool(off_pct >= 80.0));
    out.insert("classes", cls_obj);
    out.insert("remotesCount", Json::Num(remotes.len() as f64));
    out.insert("remotes", Json::Arr(remotes));
    out.insert("scriptsCount", Json::Num(scripts.len() as f64));
    out.insert("scripts", Json::Arr(scripts));
    if has_pos {
        let mut bounds = Json::obj();
        bounds.insert(
            "min",
            Json::Arr(vec![
                Json::Num(min_pos[0]),
                Json::Num(min_pos[1]),
                Json::Num(min_pos[2]),
            ]),
        );
        bounds.insert(
            "max",
            Json::Arr(vec![
                Json::Num(max_pos[0]),
                Json::Num(max_pos[1]),
                Json::Num(max_pos[2]),
            ]),
        );
        out.insert("bounds", bounds);
    }
    out
}

pub fn clean_rbxmx(input_path: &str, output_path: &str, disable_shadows: bool) -> Json {
    let Ok(mut content) = fs::read_to_string(input_path) else {
        let mut e = Json::obj();
        e.insert("error", Json::Str(format!("Cannot read {}", input_path)));
        return e;
    };
    let orig_len = content.len();
    let mut stripped_tags = 0usize;
    let mut shadows_disabled = 0usize;

    for prop in HEAVY_BINARY_PROPS {
        let needle = format!("name=\"{}\"", prop);
        loop {
            let Some(attr_pos) = content.find(&needle) else {
                break;
            };
            let Some(tag_start) = content[..attr_pos].rfind('<') else {
                break;
            };
            let Some(tag_end_rel) = content[tag_start..].find('>') else {
                break;
            };
            let tag_end = tag_start + tag_end_rel;
            let header = &content[tag_start + 1..tag_end];
            let tag_name = header.split_whitespace().next().unwrap_or("");
            if header.ends_with('/') {
                content.replace_range(tag_start..=tag_end, "");
                stripped_tags += 1;
            } else {
                let close_tag = format!("</{}>", tag_name);
                if let Some(close_rel) = content[tag_end + 1..].find(&close_tag) {
                    let remove_end = tag_end + 1 + close_rel + close_tag.len();
                    content.replace_range(tag_start..remove_end, "");
                    stripped_tags += 1;
                } else {
                    break;
                }
            }
        }
    }

    if disable_shadows {
        shadows_disabled = content
            .matches("<bool name=\"CastShadow\">true</bool>")
            .count();
        content = content.replace(
            "<bool name=\"CastShadow\">true</bool>",
            "<bool name=\"CastShadow\">false</bool>",
        );
    }

    let mut junk_hits = 0usize;
    for junk in JUNK_NAMES {
        junk_hits += content
            .matches(&format!("<string name=\"Name\">{}</string>", junk))
            .count();
    }

    if let Err(err) = fs::write(output_path, &content) {
        let mut e = Json::obj();
        e.insert("error", Json::Str(format!("Write failed: {}", err)));
        return e;
    }

    let mut out = Json::obj();
    out.insert("ok", Json::Bool(true));
    out.insert("input", Json::Str(input_path.to_string()));
    out.insert("output", Json::Str(output_path.to_string()));
    out.insert("beforeKB", Json::Num((orig_len as f64) / 1024.0));
    out.insert("afterKB", Json::Num((content.len() as f64) / 1024.0));
    out.insert("heavyTagsStripped", Json::Num(stripped_tags as f64));
    out.insert("shadowsDisabled", Json::Num(shadows_disabled as f64));
    out.insert("junkItemsDetected", Json::Num(junk_hits as f64));
    out
}

pub fn render_topdown_svg(input_path: &str, output_svg: &str) -> Json {
    let Ok(raw) = fs::read_to_string(input_path) else {
        let mut e = Json::obj();
        e.insert("error", Json::Str(format!("Cannot read {}", input_path)));
        return e;
    };

    let mut boxes: Vec<(f64, f64, f64, f64, String)> = Vec::new();
    let mut min_x = f64::INFINITY;
    let mut max_x = f64::NEG_INFINITY;
    let mut min_z = f64::INFINITY;
    let mut max_z = f64::NEG_INFINITY;

    for chunk in raw.split("<Item class=\"").skip(1) {
        let Some(end) = chunk.find('"') else {
            continue;
        };
        let cls = &chunk[..end];
        if !matches!(cls, "Part" | "MeshPart" | "WedgePart" | "SpawnLocation") {
            continue;
        }
        let Some(props) = extract_tag(chunk, "<Properties>", "</Properties>") else {
            continue;
        };
        let name = extract_tag(props, "<string name=\"Name\">", "</string>").unwrap_or(cls);
        let Some(cf) =
            extract_tag(props, "<CoordinateFrame name=\"CFrame\">", "</CoordinateFrame>")
        else {
            continue;
        };
        let (Some(xs), Some(zs)) = (extract_tag(cf, "<X>", "</X>"), extract_tag(cf, "<Z>", "</Z>"))
        else {
            continue;
        };
        let (Ok(x), Ok(z)) = (xs.parse::<f64>(), zs.parse::<f64>()) else {
            continue;
        };
        let (mut sx, mut sz) = (4.0_f64, 4.0_f64);
        if let Some(size_tag) = extract_tag(props, "<Vector3 name=\"size\">", "</Vector3>")
            .or_else(|| extract_tag(props, "<Vector3 name=\"Size\">", "</Vector3>"))
        {
            if let (Some(a), Some(b)) = (
                extract_tag(size_tag, "<X>", "</X>"),
                extract_tag(size_tag, "<Z>", "</Z>"),
            ) {
                sx = a.parse::<f64>().unwrap_or(4.0).clamp(0.5, 400.0);
                sz = b.parse::<f64>().unwrap_or(4.0).clamp(0.5, 400.0);
            }
        }
        min_x = min_x.min(x - sx * 0.5);
        max_x = max_x.max(x + sx * 0.5);
        min_z = min_z.min(z - sz * 0.5);
        max_z = max_z.max(z + sz * 0.5);
        boxes.push((x, z, sx, sz, name.to_string()));
        if boxes.len() >= 4000 {
            break;
        }
    }

    if boxes.is_empty() {
        let mut e = Json::obj();
        e.insert("error", Json::Str("No renderable parts found".to_string()));
        return e;
    }

    let w = (max_x - min_x).max(1.0);
    let h = (max_z - min_z).max(1.0);
    let pad = 20.0;
    let canvas = 960.0;
    let scale = (canvas - pad * 2.0) / w.max(h);

    let mut svg = format!(
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{}\" height=\"{}\" viewBox=\"0 0 {} {}\" style=\"background:#0f172a\">\n",
        canvas, canvas, canvas, canvas
    );
    svg.push_str(&format!(
        "<text x=\"16\" y=\"24\" fill=\"#38bdf8\" font-family=\"monospace\" font-size=\"14\">Dex Rust Top-Down Floorplan ({} parts | {:.0}x{:.0} studs)</text>\n",
        boxes.len(),
        w,
        h
    ));
    for (x, z, sx, sz, name) in &boxes {
        let px = pad + (x - sx * 0.5 - min_x) * scale;
        let pz = pad + (z - sz * 0.5 - min_z) * scale;
        let pw = (sx * scale).max(1.5);
        let ph = (sz * scale).max(1.5);
        let fill = if name.to_lowercase().contains("spawn") {
            "#22c55e"
        } else if name.to_lowercase().contains("wall") {
            "#94a3b8"
        } else {
            "#38bdf8"
        };
        svg.push_str(&format!(
            "<rect x=\"{:.1}\" y=\"{:.1}\" width=\"{:.1}\" height=\"{:.1}\" fill=\"{}\" fill-opacity=\"0.35\" stroke=\"{}\" stroke-width=\"0.6\"/>\n",
            px, pz, pw, ph, fill, fill
        ));
    }
    svg.push_str("</svg>\n");

    if let Err(err) = fs::write(output_svg, &svg) {
        let mut e = Json::obj();
        e.insert("error", Json::Str(format!("SVG write failed: {}", err)));
        return e;
    }

    let mut out = Json::obj();
    out.insert("ok", Json::Bool(true));
    out.insert("svgPath", Json::Str(output_svg.to_string()));
    out.insert("partsRendered", Json::Num(boxes.len() as f64));
    out.insert("svgBytes", Json::Num(svg.len() as f64));
    out
}

pub fn android_screenshot(output_png: &str) -> Json {
    let status = Command::new("rish")
        .args(["-c", &format!("screencap -p \"{}\"", output_png)])
        .status()
        .or_else(|_| Command::new("screencap").args(["-p", output_png]).status());
    let mut out = Json::obj();
    match status {
        Ok(s) if s.success() => {
            out.insert("ok", Json::Bool(true));
            out.insert("path", Json::Str(output_png.to_string()));
        }
        Ok(s) => {
            out.insert("ok", Json::Bool(false));
            out.insert(
                "error",
                Json::Str(format!("screencap exited with status {:?}", s.code())),
            );
        }
        Err(e) => {
            out.insert("ok", Json::Bool(false));
            out.insert("error", Json::Str(format!("screencap unavailable: {}", e)));
        }
    }
    out
}
