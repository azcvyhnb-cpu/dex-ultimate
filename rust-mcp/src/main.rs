//! dex-explorer-rust-mcp v2.4.0
//! Zero-Dependency Native ARM64 Rust MCP Server — 100% Drop-In Wire Compatible with wooxps/dex-explorer
//! Exposes ALL 147 tools:
//! - 6 Core Pairing / Session / Catalog Tools
//! - 136 Exact wooxps/dex-explorer Live WebSocket Bridge Tools
//! - 5 Native Rust Superpowers (Script Search, .rbxmx Auditor, .rbxmx Cleaner, 2D Top-Down SVG, Android Screenshot)

mod broker;
mod crypto;
mod engine;
mod json;
mod tools;
mod ws;

use broker::Broker;
use json::Json;
use std::env;
use std::io::{self, BufRead, BufReader, Write};

const SERVER_NAME: &str = "dex-explorer-rust-mcp";
const SERVER_VERSION: &str = "2.4.0";

struct ToolMeta {
    name: &'static str,
    category: &'static str,
    grant: &'static str,
    desc: &'static str,
}

const CORE_TOOLS: &[ToolMeta] = &[
    ToolMeta {
        name: "dex_create_pairing",
        category: "Dex",
        grant: "pair",
        desc: "Create an expiring one-time code (port.dxpair_...) to connect Dex Explorer to this Rust MCP host.",
    },
    ToolMeta {
        name: "dex_list_sessions",
        category: "Dex",
        grant: "inspect",
        desc: "List paired Dex clients, game identity, permissions and safe connection diagnostics.",
    },
    ToolMeta {
        name: "dex_get_command",
        category: "Dex",
        grant: "inspect",
        desc: "Read the known outcome of a prior command without executing it again.",
    },
    ToolMeta {
        name: "dex_list_tools",
        category: "Dex",
        grant: "inspect",
        desc: "Browse all 147 Dex & Rust MCP tools by keyword or category.",
    },
    ToolMeta {
        name: "dex_suggest_tools",
        category: "Dex",
        grant: "inspect",
        desc: "Find matching Dex tools by keyword, prioritizing command names.",
    },
    ToolMeta {
        name: "dex_tool_schema",
        category: "Dex",
        grant: "inspect",
        desc: "Read one Dex tool description and required grant.",
    },
];

const RUST_TOOLS: &[ToolMeta] = &[
    ToolMeta {
        name: "dex_rust_search_scripts",
        category: "Rust",
        grant: "inspect",
        desc: "Sub-millisecond native Rust full-text search across local decompiled .luau/.lua folders (0 Roblox FPS cost).",
    },
    ToolMeta {
        name: "dex_rust_audit_rbxmx",
        category: "Rust",
        grant: "inspect",
        desc: "Instant native Rust .rbxmx 60 FPS mobile auditor (CastShadow ratio, class counts, 3D bounds, Remotes/Scripts).",
    },
    ToolMeta {
        name: "dex_rust_clean_rbxmx",
        category: "Rust",
        grant: "inspect",
        desc: "Strip heavy binary XML tags (PhysicsData/SmoothGrid), disable CastShadow for 60 FPS mobile, and count junk debris.",
    },
    ToolMeta {
        name: "dex_rust_topdown_svg",
        category: "Rust",
        grant: "inspect",
        desc: "Render a 2D Top-Down Architectural Floorplan SVG from any .rbxmx map for instant spatial inspection.",
    },
    ToolMeta {
        name: "dex_android_screenshot",
        category: "Rust",
        grant: "inspect",
        desc: "Capture foreground Android screen PNG via screencap/Shizuku (works on Android unlike original Windows-only host).",
    },
];

fn all_tool_metas() -> Vec<ToolMeta> {
    let mut out = Vec::with_capacity(CORE_TOOLS.len() + tools::WIRE_TOOLS.len() + RUST_TOOLS.len());
    for t in CORE_TOOLS {
        out.push(ToolMeta {
            name: t.name,
            category: t.category,
            grant: t.grant,
            desc: t.desc,
        });
    }
    for t in tools::WIRE_TOOLS {
        out.push(ToolMeta {
            name: t.name,
            category: "Dex",
            grant: t.grant,
            desc: t.desc,
        });
    }
    for t in RUST_TOOLS {
        out.push(ToolMeta {
            name: t.name,
            category: t.category,
            grant: t.grant,
            desc: t.desc,
        });
    }
    out
}

fn build_dex_ui_catalog(metas: &[ToolMeta]) -> Json {
    let mut arr = Vec::with_capacity(metas.len());
    for t in metas {
        let mut o = Json::obj();
        o.insert("name", Json::Str(t.name.to_string()));
        o.insert("category", Json::Str(t.category.to_string()));
        o.insert("grant", Json::Str(t.grant.to_string()));
        o.insert(
            "description",
            Json::Str(t.desc.chars().take(160).collect()),
        );
        arr.push(o);
    }
    Json::Arr(arr)
}

fn input_schema_for(name: &str) -> Json {
    let mut schema = Json::obj();
    schema.insert("type", Json::Str("object".into()));
    let mut props = Json::obj();
    let mut req: Vec<Json> = Vec::new();

    let mut add_str = |k: &str, desc: &str, required: bool| {
        let mut p = Json::obj();
        p.insert("type", Json::Str("string".into()));
        p.insert("description", Json::Str(desc.into()));
        props.insert(k, p);
        if required {
            req.push(Json::Str(k.into()));
        }
    };

    match name {
        "dex_get_command" => {
            add_str("sessionId", "Session UUID", true);
            add_str("commandId", "Command UUID", true);
        }
        "dex_list_tools" => {
            add_str("search", "Optional keyword", false);
            add_str("category", "Optional category (Dex or Rust)", false);
        }
        "dex_suggest_tools" => {
            add_str("search", "Keyword", true);
        }
        "dex_tool_schema" => {
            add_str("name", "Tool name", true);
        }
        "dex_rust_search_scripts" => {
            add_str("dir", "Absolute directory containing .luau/.lua files", true);
            add_str("query", "Case-insensitive search text", true);
        }
        "dex_rust_audit_rbxmx" => {
            add_str("path", "Absolute path to .rbxmx/.rbxlx file", true);
        }
        "dex_rust_clean_rbxmx" => {
            add_str("input", "Input .rbxmx path", true);
            add_str("output", "Output cleaned .rbxmx path", true);
            let mut b = Json::obj();
            b.insert("type", Json::Str("boolean".into()));
            props.insert("disableShadows", b);
        }
        "dex_rust_topdown_svg" => {
            add_str("input", "Input .rbxmx/.rbxlx path", true);
            add_str("output", "Output .svg path", true);
        }
        "dex_android_screenshot" => {
            add_str("output", "Output .png path", true);
        }
        _ => {
            add_str("sessionId", "Optional target Dex session UUID", false);
            add_str("commandId", "Optional idempotency command UUID", false);
            schema.insert("additionalProperties", Json::Bool(true));
        }
    }

    schema.insert("properties", props);
    if !req.is_empty() {
        schema.insert("required", Json::Arr(req));
    }
    schema
}

fn build_mcp_tools_list(metas: &[ToolMeta]) -> Json {
    let mut arr = Vec::with_capacity(metas.len());
    for t in metas {
        let mut o = Json::obj();
        o.insert("name", Json::Str(t.name.to_string()));
        o.insert("description", Json::Str(t.desc.to_string()));
        o.insert("inputSchema", input_schema_for(t.name));
        arr.push(o);
    }
    let mut res = Json::obj();
    res.insert("tools", Json::Arr(arr));
    res
}

fn mcp_result(value: Json, is_error: bool) -> Json {
    let mut item = Json::obj();
    item.insert("type", Json::Str("text".into()));
    item.insert("text", Json::Str(value.to_string()));
    let mut out = Json::obj();
    out.insert("content", Json::Arr(vec![item]));
    if is_error {
        out.insert("isError", Json::Bool(true));
    }
    out
}

fn err_json(code: &str, msg: &str) -> Json {
    let mut e = Json::obj();
    e.insert("code", Json::Str(code.into()));
    e.insert("message", Json::Str(msg.into()));
    let mut wrap = Json::obj();
    wrap.insert("error", e);
    wrap
}

fn run_bench() {
    use std::time::Instant;
    let sample = r#"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"dex_get_tree","arguments":{"depth":3,"limit":100,"note":"line1\nquote:\"ok\""}}}"#;
    let t0 = Instant::now();
    let mut acc = 0usize;
    for _ in 0..5000 {
        let v = json::parse(sample).unwrap();
        let s = v.to_string();
        acc ^= s.len();
    }
    let dt_json = t0.elapsed();

    let t1 = Instant::now();
    let mut hacc = 0u8;
    for _ in 0..5000 {
        hacc ^= crypto::sha256_hex(sample.as_bytes()).as_bytes()[0];
    }
    let dt_sha = t1.elapsed();

    let t2 = Instant::now();
    let mut wacc = 0usize;
    for _ in 0..20000 {
        let f = ws::encode_frame(0x81, sample.as_bytes());
        wacc ^= f.len();
    }
    let dt_ws = t2.elapsed();

    println!(
        "dex-explorer-mcp v{} bench (guard={},{},{}):\n  JSON parse+encode x5000: {:?} ({:.1} us/op)\n  SHA-256 hex       x5000: {:?} ({:.1} us/op)\n  WS frame coalesce x20000: {:?} ({:.2} us/op)",
        SERVER_VERSION,
        acc,
        hacc,
        wacc,
        dt_json,
        dt_json.as_secs_f64() * 1e6 / 5000.0,
        dt_sha,
        dt_sha.as_secs_f64() * 1e6 / 5000.0,
        dt_ws,
        dt_ws.as_secs_f64() * 1e6 / 20000.0
    );
}

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.iter().any(|a| a == "--version" || a == "-V") {
        println!("{} v{}", SERVER_NAME, SERVER_VERSION);
        return;
    }
    if args.iter().any(|a| a == "--bench") {
        run_bench();
        return;
    }
    let args: Vec<String> = env::args().collect();
    if args.iter().any(|a| a == "--version" || a == "-v") {
        let metas = all_tool_metas();
        println!(
            "{} {} (ARM64 Native Rust, Zero-Dependency, {} tools)",
            SERVER_NAME,
            SERVER_VERSION,
            metas.len()
        );
        return;
    }

    let metas = all_tool_metas();
    let ui_catalog = build_dex_ui_catalog(&metas);
    let broker = Broker::new(ui_catalog);
    match broker.start() {
        Ok(port) => {
            eprintln!(
                "[Dex Rust MCP v{}] Ready on 127.0.0.1:{} ({} tools). Call dex_create_pairing.",
                SERVER_VERSION,
                port,
                metas.len()
            );
        }
        Err(e) => {
            eprintln!("[Dex Rust MCP] Failed to bind broker: {}", e);
            std::process::exit(1);
        }
    }

    let stdin = io::stdin();
    let mut stdout = io::stdout();

    for line in BufReader::new(stdin.lock()).lines().flatten() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        let Ok(req) = json::parse(trimmed) else {
            continue;
        };
        let id = req.get("id").cloned().unwrap_or(Json::Null);
        let method = req.get("method").and_then(|v| v.as_str()).unwrap_or("");
        if method == "notifications/initialized" || method.starts_with("notifications/") {
            continue;
        }

        let result_val = match method {
            "initialize" => {
                let mut info = Json::obj();
                info.insert("name", Json::Str(SERVER_NAME.into()));
                info.insert("version", Json::Str(SERVER_VERSION.into()));
                let mut caps = Json::obj();
                caps.insert("tools", Json::obj());
                let mut res = Json::obj();
                res.insert("protocolVersion", Json::Str("2024-11-05".into()));
                res.insert("capabilities", caps);
                res.insert("serverInfo", info);
                res
            }
            "tools/list" => build_mcp_tools_list(&metas),
            "tools/call" => {
                let params = req.get("params").cloned().unwrap_or_else(Json::obj);
                let name = params.get("name").and_then(|v| v.as_str()).unwrap_or("");
                let call_args = params.get("arguments").cloned().unwrap_or_else(Json::obj);

                match name {
                    "dex_create_pairing" => mcp_result(broker.create_pairing(), false),
                    "dex_list_sessions" => mcp_result(broker.list_sessions(), false),
                    "dex_get_command" => {
                        let sid = call_args.get("sessionId").and_then(|v| v.as_str()).unwrap_or("");
                        let cid = call_args.get("commandId").and_then(|v| v.as_str()).unwrap_or("");
                        match broker.get_command(sid, cid) {
                            Ok(v) => mcp_result(v, false),
                            Err((c, m)) => mcp_result(err_json(&c, &m), true),
                        }
                    }
                    "dex_list_tools" | "dex_suggest_tools" => {
                        let search = call_args
                            .get("search")
                            .and_then(|v| v.as_str())
                            .unwrap_or("")
                            .to_lowercase();
                        let cat = call_args
                            .get("category")
                            .and_then(|v| v.as_str())
                            .unwrap_or("")
                            .to_lowercase();
                        let limit = call_args
                            .get("limit")
                            .and_then(|v| v.as_i64())
                            .unwrap_or(if name == "dex_suggest_tools" { 10 } else { 50 })
                            .clamp(1, 200) as usize;
                        let mut matches = Vec::new();
                        for t in &metas {
                            if !cat.is_empty() && t.category.to_lowercase() != cat {
                                continue;
                            }
                            if !search.is_empty()
                                && !t.name.to_lowercase().contains(&search)
                                && !t.desc.to_lowercase().contains(&search)
                            {
                                continue;
                            }
                            let mut o = Json::obj();
                            o.insert("name", Json::Str(t.name.into()));
                            o.insert("category", Json::Str(t.category.into()));
                            o.insert("grant", Json::Str(t.grant.into()));
                            matches.push(o);
                        }
                        let total = matches.len();
                        matches.truncate(limit);
                        let mut out = Json::obj();
                        out.insert("total", Json::Num(total as f64));
                        out.insert("tools", Json::Arr(matches));
                        mcp_result(out, false)
                    }
                    "dex_tool_schema" => {
                        let tname = call_args.get("name").and_then(|v| v.as_str()).unwrap_or("");
                        if let Some(m) = metas.iter().find(|t| t.name == tname) {
                            let mut o = Json::obj();
                            o.insert("name", Json::Str(m.name.into()));
                            o.insert("category", Json::Str(m.category.into()));
                            o.insert("grant", Json::Str(m.grant.into()));
                            o.insert("description", Json::Str(m.desc.into()));
                            o.insert("inputSchema", input_schema_for(m.name));
                            mcp_result(o, false)
                        } else {
                            mcp_result(err_json("unknown_command", "Unknown Dex tool"), true)
                        }
                    }
                    "dex_rust_search_scripts" => {
                        let dir = call_args.get("dir").and_then(|v| v.as_str()).unwrap_or("");
                        let q = call_args.get("query").and_then(|v| v.as_str()).unwrap_or("");
                        mcp_result(engine::search_scripts(dir, q, 60), false)
                    }
                    "dex_rust_audit_rbxmx" => {
                        let p = call_args.get("path").and_then(|v| v.as_str()).unwrap_or("");
                        mcp_result(engine::audit_rbxmx(p), false)
                    }
                    "dex_rust_clean_rbxmx" => {
                        let inp = call_args.get("input").and_then(|v| v.as_str()).unwrap_or("");
                        let outp = call_args.get("output").and_then(|v| v.as_str()).unwrap_or("");
                        let dis = call_args
                            .get("disableShadows")
                            .and_then(|v| v.as_bool())
                            .unwrap_or(true);
                        mcp_result(engine::clean_rbxmx(inp, outp, dis), false)
                    }
                    "dex_rust_topdown_svg" => {
                        let inp = call_args.get("input").and_then(|v| v.as_str()).unwrap_or("");
                        let outp = call_args.get("output").and_then(|v| v.as_str()).unwrap_or("");
                        mcp_result(engine::render_topdown_svg(inp, outp), false)
                    }
                    "dex_android_screenshot" => {
                        let outp = call_args
                            .get("output")
                            .and_then(|v| v.as_str())
                            .unwrap_or("/storage/emulated/0/Download/dex_screen.png");
                        mcp_result(engine::android_screenshot(outp), false)
                    }
                    _ => {
                        if let Some(wt) = tools::find_wire_tool(name) {
                            match broker.execute_wire_command(wt.name, wt.grant, &call_args) {
                                Ok(v) => {
                                    let is_err =
                                        v.get("state").and_then(|s| s.as_str()) != Some("completed");
                                    mcp_result(v, is_err)
                                }
                                Err((c, m)) => mcp_result(err_json(&c, &m), true),
                            }
                        } else {
                            mcp_result(err_json("unknown_tool", "Unknown MCP tool"), true)
                        }
                    }
                }
            }
            _ => Json::obj(),
        };

        let mut resp = Json::obj();
        resp.insert("jsonrpc", Json::Str("2.0".into()));
        resp.insert("id", id);
        resp.insert("result", result_val);
        let _ = writeln!(stdout, "{}", resp.to_string());
        let _ = stdout.flush();
    }
}
