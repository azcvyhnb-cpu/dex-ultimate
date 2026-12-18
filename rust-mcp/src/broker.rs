use crate::crypto::{gen_token, iso_utc, now_ms, sha256_hex, uuidv4, ws_accept_key};
use crate::json::{self, Json};
use crate::tools;
use crate::ws::{read_ws_message, WsEvent, WsWriter};
use std::collections::{BTreeMap, HashMap, HashSet, VecDeque};
use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::{Arc, Condvar, Mutex};
use std::thread;
use std::time::Duration;

pub const PROTOCOL_VERSION: i64 = 1;
const DEFAULT_PORT: u16 = 37429;
const MAX_PORT: u16 = 37449;
const SESSION_TTL_MS: u64 = 4 * 3600 * 1000;
const PAIRING_TTL_MS: u64 = 120 * 1000;
const TICKET_TTL_MS: u64 = 20 * 1000;
const COMMAND_TIMEOUT_MS: u64 = 30 * 1000;

#[derive(Clone)]
pub struct Grants {
    pub inspect: bool,
    pub edit: bool,
    pub execute: bool,
}

impl Grants {
    pub fn to_json(&self) -> Json {
        let mut o = Json::obj();
        o.insert("inspect", Json::Bool(self.inspect));
        o.insert("edit", Json::Bool(self.edit));
        o.insert("execute", Json::Bool(self.execute));
        o
    }
    pub fn allows(&self, grant: &str) -> bool {
        match grant {
            "inspect" => self.inspect,
            "edit" => self.edit,
            "execute" => self.execute,
            _ => true,
        }
    }
}

pub struct CommandRecord {
    pub id: String,
    pub name: String,
    pub grant: String,
    pub args: Json,
    pub state: String,
    pub connection_id: Option<String>,
    pub deadline: u64,
    pub result: Option<Json>,
    pub error: Option<Json>,
}

impl CommandRecord {
    pub fn to_result_json(&self) -> Json {
        let mut o = Json::obj();
        o.insert("commandId", Json::Str(self.id.clone()));
        o.insert("state", Json::Str(self.state.clone()));
        if self.state == "completed" {
            o.insert("result", self.result.clone().unwrap_or(Json::Null));
        }
        if let Some(err) = &self.error {
            o.insert("error", err.clone());
        }
        o
    }
}

pub struct Session {
    pub id: String,
    pub agent_hash: String,
    pub grants: Grants,
    pub info: Json,
    pub capabilities: Vec<String>,
    pub disabled_tools: HashSet<String>,
    pub paused: bool,
    pub tool_controls: bool,
    pub connected_at: u64,
    pub expires_at: u64,
    pub revoked: bool,
    pub blocked: bool,
    pub connection_id: Option<String>,
    pub writer: Option<WsWriter>,
    pub commands: HashMap<String, CommandRecord>,
    pub queue: VecDeque<String>,
}

impl Session {
    pub fn summary(&self) -> Json {
        let mut o = Json::obj();
        o.insert("sessionId", Json::Str(self.id.clone()));
        o.insert("info", self.info.clone());
        o.insert("grants", self.grants.to_json());
        o.insert("connected", Json::Bool(self.writer.is_some()));
        o.insert("blocked", Json::Bool(self.blocked));
        o.insert("expiresAt", Json::Str(iso_utc(self.expires_at)));
        o.insert("connectedAt", Json::Num(self.connected_at as f64));
        let mut caps = Json::obj();
        caps.insert("protocol", Json::Num(PROTOCOL_VERSION as f64));
        caps.insert("scope", Json::Str("client".to_string()));
        caps.insert(
            "commands",
            Json::Arr(self.capabilities.iter().cloned().map(Json::Str).collect()),
        );
        o.insert("capabilities", caps);
        o
    }
}

pub struct Diagnostics {
    pub upgrade_attempts: u64,
    pub accepted_upgrades: u64,
    pub authenticated_connections: u64,
    pub http_requests: u64,
    pub tunnel_requests: u64,
    pub registrations: u64,
    pub rejected_host: u64,
    pub last_event: String,
}

pub struct BrokerInner {
    pub port: u16,
    pub pairings: HashMap<String, u64>,
    pub tickets: HashMap<String, (String, u64)>,
    pub sessions: HashMap<String, Session>,
    pub diag: Diagnostics,
    pub tool_catalog_json: Json,
}

#[derive(Clone)]
pub struct Broker {
    pub inner: Arc<Mutex<BrokerInner>>,
    pub notify: Arc<Condvar>,
}

impl Broker {
    pub fn new(tool_catalog_json: Json) -> Self {
        Self {
            inner: Arc::new(Mutex::new(BrokerInner {
                port: DEFAULT_PORT,
                pairings: HashMap::new(),
                tickets: HashMap::new(),
                sessions: HashMap::new(),
                diag: Diagnostics {
                    upgrade_attempts: 0,
                    accepted_upgrades: 0,
                    authenticated_connections: 0,
                    http_requests: 0,
                    tunnel_requests: 0,
                    registrations: 0,
                    rejected_host: 0,
                    last_event: "ready".to_string(),
                },
                tool_catalog_json,
            })),
            notify: Arc::new(Condvar::new()),
        }
    }

    pub fn start(&self) -> Result<u16, String> {
        let mut bound = None;
        for port in DEFAULT_PORT..=MAX_PORT {
            if let Ok(listener) = TcpListener::bind(("127.0.0.1", port)) {
                bound = Some((listener, port));
                break;
            }
        }
        let Some((listener, port)) = bound else {
            return Err("No free loopback port in 37429..37449".to_string());
        };
        self.inner.lock().unwrap().port = port;

        let hb_broker = self.clone();
        thread::spawn(move || loop {
            thread::sleep(Duration::from_secs(15));
            let writers: Vec<WsWriter> = {
                let mut st = hb_broker.inner.lock().unwrap();
                let now = now_ms();
                st.pairings.retain(|_, exp| *exp > now);
                st.sessions
                    .values()
                    .filter(|s| !s.revoked && s.expires_at > now)
                    .filter_map(|s| s.writer.clone())
                    .collect()
            };
            let ping_msg = format!("{{\"type\":\"ping\",\"time\":{}}}", now_ms());
            for w in writers {
                let _ = w.send_text(&ping_msg);
            }
        });

        let broker = self.clone();
        thread::spawn(move || {
            for stream in listener.incoming().flatten() {
                let _ = stream.set_nodelay(true);
                let _ = stream.set_read_timeout(Some(Duration::from_secs(30)));
                let _ = stream.set_write_timeout(Some(Duration::from_secs(15)));
                let b = broker.clone();
                thread::spawn(move || b.handle_tcp(stream));
            }
        });
        Ok(port)
    }

    pub fn create_pairing(&self) -> Json {
        let mut st = self.inner.lock().unwrap();
        let now = now_ms();
        st.pairings.retain(|_, exp| *exp > now);
        let secret = gen_token("dxpair_");
        let exp = now + PAIRING_TTL_MS;
        st.pairings.insert(sha256_hex(secret.as_bytes()), exp);
        let mut o = Json::obj();
        o.insert("pairingCode", Json::Str(format!("{}.{}", st.port, secret)));
        o.insert("expiresAt", Json::Str(iso_utc(exp)));
        o.insert(
            "instructions",
            Json::Str(
                "Paste this one-time code into Dex > Dex MCP > Connection, then choose permissions in Dex."
                    .to_string(),
            ),
        );
        o
    }

    pub fn list_sessions(&self) -> Json {
        let st = self.inner.lock().unwrap();
        let now = now_ms();
        let sessions: Vec<Json> = st
            .sessions
            .values()
            .filter(|s| !s.revoked && s.expires_at > now)
            .map(|s| s.summary())
            .collect();
        let mut diag = Json::obj();
        diag.insert("version", Json::Str("2.1.0".into()));
        diag.insert("port", Json::Num(st.port as f64));
        diag.insert("httpRequests", Json::Num(st.diag.http_requests as f64));
        diag.insert("tunnelRequests", Json::Num(st.diag.tunnel_requests as f64));
        diag.insert("registrations", Json::Num(st.diag.registrations as f64));
        diag.insert("upgradeAttempts", Json::Num(st.diag.upgrade_attempts as f64));
        diag.insert("acceptedUpgrades", Json::Num(st.diag.accepted_upgrades as f64));
        diag.insert(
            "authenticatedConnections",
            Json::Num(st.diag.authenticated_connections as f64),
        );
        diag.insert("rejectedHost", Json::Num(st.diag.rejected_host as f64));
        diag.insert("lastEvent", Json::Str(st.diag.last_event.clone()));
        let mut out = Json::obj();
        out.insert("sessions", Json::Arr(sessions));
        out.insert("diagnostics", diag);
        out
    }

    pub fn get_command(&self, session_id: &str, command_id: &str) -> Result<Json, (String, String)> {
        let st = self.inner.lock().unwrap();
        let Some(s) = st.sessions.get(session_id) else {
            return Err(("session_expired".into(), "Dex session not found".into()));
        };
        let Some(cmd) = s.commands.get(command_id) else {
            return Err(("unknown_command".into(), "Command not found in session".into()));
        };
        Ok(cmd.to_result_json())
    }

    pub fn execute_wire_command(
        &self,
        name: &str,
        grant: &str,
        raw_args: &Json,
    ) -> Result<Json, (String, String)> {
        let req_session = raw_args
            .get("sessionId")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());
        let req_cmd_id = raw_args
            .get("commandId")
            .and_then(|v| v.as_str())
            .map(|s| s.to_string());

        let mut payload = BTreeMap::new();
        if let Some(obj) = raw_args.as_obj() {
            for (k, v) in obj {
                if k != "sessionId" && k != "commandId" {
                    payload.insert(k.clone(), v.clone());
                }
            }
        }
        let payload_json = Json::Obj(payload);

        let (sid, cmd_id, deadline) = {
            let mut st = self.inner.lock().unwrap();
            let now = now_ms();
            let sid = match req_session {
                Some(id) => id,
                None => {
                    let active: Vec<String> = st
                        .sessions
                        .values()
                        .filter(|s| !s.revoked && s.expires_at > now)
                        .map(|s| s.id.clone())
                        .collect();
                    if active.len() != 1 {
                        return Err((
                            "session_required".into(),
                            if active.is_empty() {
                                "No Dex session is paired. Call dex_create_pairing and connect in Dex.".into()
                            } else {
                                "Supply sessionId from dex_list_sessions when several sessions are paired.".into()
                            },
                        ));
                    }
                    active[0].clone()
                }
            };

            let Some(session) = st.sessions.get_mut(&sid) else {
                return Err(("session_expired".into(), "Dex session missing or expired".into()));
            };
            if session.revoked || session.expires_at <= now {
                return Err(("session_expired".into(), "Dex session expired".into()));
            }
            if session.paused {
                return Err(("bridge_paused".into(), "Dex MCP is paused in Dex".into()));
            }
            if session.disabled_tools.contains(name) {
                return Err((
                    "command_disabled".into(),
                    format!("{} is disabled in Dex MCP", name),
                ));
            }
            if !session.grants.allows(grant) {
                return Err((
                    "permission_denied".into(),
                    format!("Enable {} permission in Dex MCP first", grant),
                ));
            }
            if session.writer.is_none() {
                return Err((
                    "not_connected".into(),
                    "Dex is paired but WebSocket connection is offline".into(),
                ));
            }
            if session.blocked {
                return Err((
                    "outcome_unknown".into(),
                    "Previous command outcome unknown; reconnect Dex first".into(),
                ));
            }

            let cmd_id = req_cmd_id.unwrap_or_else(uuidv4);
            if let Some(existing) = session.commands.get(&cmd_id) {
                if matches!(
                    existing.state.as_str(),
                    "completed" | "failed" | "cancelled" | "outcome_unknown"
                ) {
                    return Ok(existing.to_result_json());
                }
            }
            let deadline = now + COMMAND_TIMEOUT_MS;
            session.commands.insert(
                cmd_id.clone(),
                CommandRecord {
                    id: cmd_id.clone(),
                    name: name.to_string(),
                    grant: grant.to_string(),
                    args: payload_json,
                    state: "queued".to_string(),
                    connection_id: None,
                    deadline,
                    result: None,
                    error: None,
                },
            );
            session.queue.push_back(cmd_id.clone());
            Self::pump_locked(session);
            (sid, cmd_id, deadline)
        };

        let mut st = self.inner.lock().unwrap();
        loop {
            if let Some(s) = st.sessions.get(&sid) {
                if let Some(cmd) = s.commands.get(&cmd_id) {
                    if matches!(
                        cmd.state.as_str(),
                        "completed" | "failed" | "cancelled" | "outcome_unknown"
                    ) {
                        return Ok(cmd.to_result_json());
                    }
                } else {
                    return Err(("unknown_command".into(), "Command disappeared".into()));
                }
            } else {
                return Err(("session_expired".into(), "Session closed".into()));
            }
            let now = now_ms();
            if now >= deadline {
                if let Some(s) = st.sessions.get_mut(&sid) {
                    if let Some(cmd) = s.commands.get_mut(&cmd_id) {
                        let claimed = cmd.state == "claimed";
                        cmd.state = if claimed {
                            "outcome_unknown".into()
                        } else {
                            "cancelled".into()
                        };
                        let mut err = Json::obj();
                        err.insert(
                            "code",
                            Json::Str(if claimed {
                                "outcome_unknown".into()
                            } else {
                                "deadline_exceeded".into()
                            }),
                        );
                        err.insert(
                            "message",
                            Json::Str("Command timed out waiting for Dex".into()),
                        );
                        cmd.error = Some(err);
                        if claimed {
                            s.blocked = true;
                        }
                        let res = cmd.to_result_json();
                        Self::pump_locked(s);
                        return Ok(res);
                    }
                }
                return Err(("deadline_exceeded".into(), "Command timed out".into()));
            }
            let wait_ms = (deadline - now).min(500);
            let (guard, _) = self
                .notify
                .wait_timeout(st, Duration::from_millis(wait_ms))
                .unwrap();
            st = guard;
        }
    }

    fn pump_locked(session: &mut Session) {
        let Some(writer) = session.writer.clone() else {
            return;
        };
        if session.blocked || session.commands.values().any(|c| c.state == "claimed") {
            return;
        }
        let now = now_ms();
        while let Some(cid) = session.queue.pop_front() {
            let Some(cmd) = session.commands.get_mut(&cid) else {
                continue;
            };
            if cmd.state != "queued" {
                continue;
            }
            if !session.grants.allows(&cmd.grant) {
                cmd.state = "cancelled".into();
                let mut err = Json::obj();
                err.insert("code", Json::Str("permission_denied".into()));
                err.insert("message", Json::Str("Permission disabled in Dex".into()));
                cmd.error = Some(err);
                continue;
            }
            if cmd.deadline <= now {
                cmd.state = "cancelled".into();
                let mut err = Json::obj();
                err.insert("code", Json::Str("deadline_exceeded".into()));
                err.insert("message", Json::Str("Expired before dispatch".into()));
                cmd.error = Some(err);
                continue;
            }
            cmd.state = "claimed".into();
            cmd.connection_id = session.connection_id.clone();

            let mut msg = Json::obj();
            msg.insert("type", Json::Str("command".into()));
            msg.insert("id", Json::Str(cmd.id.clone()));
            msg.insert("name", Json::Str(cmd.name.clone()));
            msg.insert("args", cmd.args.clone());
            msg.insert("grants", session.grants.to_json());
            msg.insert("deadline", Json::Num(cmd.deadline as f64));
            let _ = writer.send_text(&msg.to_string());
            return;
        }
    }

    fn is_loopback_host(host: Option<&str>, port: u16) -> bool {
        let Some(h) = host else {
            return true;
        };
        let lower = h.trim().to_ascii_lowercase();
        lower == format!("127.0.0.1:{}", port)
            || lower == format!("localhost:{}", port)
            || lower == "127.0.0.1"
            || lower == "localhost"
    }

    fn handle_tcp(&self, mut stream: TcpStream) {
        let _ = stream.set_read_timeout(Some(Duration::from_secs(10)));
        let mut buf = Vec::with_capacity(4096);
        let mut tmp = [0u8; 4096];
        let header_end;
        loop {
            match stream.read(&mut tmp) {
                Ok(0) => return,
                Ok(n) => {
                    buf.extend_from_slice(&tmp[..n]);
                    if let Some(pos) = find_subslice(&buf, b"\r\n\r\n") {
                        header_end = pos + 4;
                        break;
                    }
                    if buf.len() > 16384 {
                        return;
                    }
                }
                Err(_) => return,
            }
        }

        let head_str = String::from_utf8_lossy(&buf[..header_end]);
        let mut lines = head_str.split("\r\n");
        let req_line = lines.next().unwrap_or("");
        let mut parts = req_line.split_whitespace();
        let method = parts.next().unwrap_or("GET").to_string();
        let full_path = parts.next().unwrap_or("/").to_string();

        let mut headers = HashMap::new();
        for line in lines {
            if let Some((k, v)) = line.split_once(':') {
                headers.insert(k.trim().to_ascii_lowercase(), v.trim().to_string());
            }
        }

        let port = self.inner.lock().unwrap().port;
        if !Self::is_loopback_host(headers.get("host").map(|s| s.as_str()), port) {
            let mut st = self.inner.lock().unwrap();
            st.diag.rejected_host += 1;
            st.diag.last_event = format!("rejected_host:{:?}", headers.get("host"));
            send_http_json(
                &mut stream,
                403,
                "{\"error\":{\"code\":\"forbidden_host\",\"message\":\"Loopback host required\"}}",
            );
            return;
        }

        let is_upgrade = headers
            .get("upgrade")
            .map(|v| v.to_ascii_lowercase().contains("websocket"))
            .unwrap_or(false);

        if is_upgrade && full_path.starts_with("/bridge/http-tunnel") {
            self.handle_http_tunnel(stream, &headers);
            return;
        }
        if is_upgrade && full_path.starts_with("/bridge/ws") {
            self.handle_ws_upgrade(stream, &full_path, &headers);
            return;
        }

        let content_len: usize = headers
            .get("content-length")
            .and_then(|v| v.parse().ok())
            .unwrap_or(0);
        if content_len > 128 * 1024 {
            send_http_json(
                &mut stream,
                413,
                "{\"error\":{\"code\":\"payload_limit\",\"message\":\"Body too large\"}}",
            );
            return;
        }
        let mut body = buf[header_end..].to_vec();
        while body.len() < content_len {
            match stream.read(&mut tmp) {
                Ok(0) => break,
                Ok(n) => body.extend_from_slice(&tmp[..n]),
                Err(_) => break,
            }
        }
        body.truncate(content_len);

        let auth_bearer = headers
            .get("authorization")
            .and_then(|v| v.strip_prefix("Bearer "))
            .map(|s| s.trim().to_string());
        let body_str = String::from_utf8_lossy(&body);
        let (status, resp_body) =
            self.dispatch_bridge_http(&method, &full_path, auth_bearer.as_deref(), &body_str);
        send_http_json(&mut stream, status, &resp_body);
    }

    fn handle_http_tunnel(&self, mut stream: TcpStream, headers: &HashMap<String, String>) {
        let ws_key = headers
            .get("sec-websocket-key")
            .map(|s| s.as_str())
            .unwrap_or("");
        if ws_key.is_empty() {
            send_http_json(&mut stream, 400, "{\"error\":{\"code\":\"missing_ws_key\"}}");
            return;
        }
        let accept = ws_accept_key(ws_key);
        let handshake = format!(
            "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {}\r\n\r\n",
            accept
        );
        if stream.write_all(handshake.as_bytes()).is_err() {
            return;
        }
        let _ = stream.set_read_timeout(Some(Duration::from_secs(10)));
        let Ok(write_clone) = stream.try_clone() else {
            return;
        };
        let writer = WsWriter::new(write_clone);
        {
            let mut st = self.inner.lock().unwrap();
            st.diag.tunnel_requests += 1;
            st.diag.last_event = "tunnel_open".to_string();
        }
        if let Ok(WsEvent::Text(raw)) = read_ws_message(&mut stream) {
            let (status, resp_body) = match json::parse(&raw) {
                Ok(req) => {
                    let method = req.get("method").and_then(|v| v.as_str()).unwrap_or("GET");
                    let path = req.get("path").and_then(|v| v.as_str()).unwrap_or("/");
                    let auth = req
                        .get("authorization")
                        .and_then(|v| v.as_str())
                        .and_then(|v| v.strip_prefix("Bearer "))
                        .map(|s| s.trim().to_string());
                    let body = req.get("body").and_then(|v| v.as_str()).unwrap_or("");
                    self.dispatch_bridge_http(method, path, auth.as_deref(), body)
                }
                Err(_) => (
                    400,
                    "{\"error\":{\"code\":\"invalid_json\",\"message\":\"Malformed tunnel request\"}}"
                        .to_string(),
                ),
            };
            let mut out = Json::obj();
            out.insert("status", Json::Num(status as f64));
            out.insert("body", Json::Str(resp_body));
            let _ = writer.send_text(&out.to_string());
            let mut st = self.inner.lock().unwrap();
            st.diag.last_event = format!("tunnel_done:{}", status);
        }
        thread::sleep(Duration::from_millis(20));
        writer.send_close(1000, "done");
    }

    fn dispatch_bridge_http(
        &self,
        method: &str,
        full_path: &str,
        auth_bearer: Option<&str>,
        body_str: &str,
    ) -> (u16, String) {
        {
            let mut st = self.inner.lock().unwrap();
            st.diag.http_requests += 1;
            st.diag.last_event = format!("{} {}", method, full_path);
        }
        if full_path == "/health" && method == "GET" {
            return (
                200,
                format!(
                    "{{\"service\":\"dex-plus-bridge\",\"protocol\":{},\"version\":\"2.1.0\",\"engine\":\"rust-arm64\"}}",
                    PROTOCOL_VERSION
                ),
            );
        }
        if full_path == "/bridge/sessions" && method == "POST" {
            let Some(code) = auth_bearer else {
                return (
                    401,
                    "{\"error\":{\"code\":\"invalid_pairing\",\"message\":\"Missing Bearer pairing code\"}}"
                        .to_string(),
                );
            };
            let parsed = match json::parse(body_str) {
                Ok(v) => v,
                Err(_) => {
                    return (
                        400,
                        "{\"error\":{\"code\":\"invalid_json\",\"message\":\"Malformed JSON\"}}"
                            .to_string(),
                    );
                }
            };
            let grants_j = parsed.get("grants");
            let grants = Grants {
                inspect: grants_j.and_then(|g| g.get("inspect")).and_then(|v| v.as_bool()).unwrap_or(true),
                edit: grants_j.and_then(|g| g.get("edit")).and_then(|v| v.as_bool()).unwrap_or(false),
                execute: grants_j.and_then(|g| g.get("execute")).and_then(|v| v.as_bool()).unwrap_or(false),
            };
            let info = parsed.get("info").cloned().unwrap_or_else(Json::obj);

            let mut st = self.inner.lock().unwrap();
            let now = now_ms();
            let key_hash = sha256_hex(code.as_bytes());
            let valid = st
                .pairings
                .get(&key_hash)
                .map(|exp| *exp > now)
                .unwrap_or(false);
            if !valid {
                st.diag.last_event = "invalid_pairing".to_string();
                return (
                    401,
                    "{\"error\":{\"code\":\"invalid_pairing\",\"message\":\"Pairing code invalid or expired\"}}"
                        .to_string(),
                );
            }
            st.pairings.remove(&key_hash);
            let agent_token = gen_token("dxb_");
            let session_id = uuidv4();
            let expires_at = now + SESSION_TTL_MS;
            st.sessions.insert(
                session_id.clone(),
                Session {
                    id: session_id.clone(),
                    agent_hash: sha256_hex(agent_token.as_bytes()),
                    grants,
                    info,
                    capabilities: Vec::new(),
                    disabled_tools: HashSet::new(),
                    paused: false,
                    tool_controls: false,
                    connected_at: now,
                    expires_at,
                    revoked: false,
                    blocked: false,
                    connection_id: None,
                    writer: None,
                    commands: HashMap::new(),
                    queue: VecDeque::new(),
                },
            );
            st.diag.registrations += 1;
            st.diag.last_event = "session_registered".to_string();

            let mut resp = Json::obj();
            resp.insert("sessionId", Json::Str(session_id));
            resp.insert("agentToken", Json::Str(agent_token));
            resp.insert("expiresAt", Json::Str(iso_utc(expires_at)));
            return (201, resp.to_string());
        }
        if full_path == "/bridge/ticket" && method == "POST" {
            let mut st = self.inner.lock().unwrap();
            let Some(sid) = Self::auth_session_id(&st, auth_bearer) else {
                return (
                    401,
                    "{\"error\":{\"code\":\"unauthorized\",\"message\":\"Invalid agent token\"}}"
                        .to_string(),
                );
            };
            let now = now_ms();
            st.tickets.retain(|_, (s, exp)| *exp > now && s != &sid);
            let ticket = gen_token("dxwt_");
            let exp = now + TICKET_TTL_MS;
            st.tickets.insert(sha256_hex(ticket.as_bytes()), (sid, exp));
            st.diag.last_event = "ticket_issued".to_string();
            let mut resp = Json::obj();
            resp.insert("ticket", Json::Str(ticket));
            resp.insert("expiresAt", Json::Str(iso_utc(exp)));
            return (200, resp.to_string());
        }
        if full_path == "/bridge/session" && matches!(method, "GET" | "PATCH" | "DELETE") {
            let mut st = self.inner.lock().unwrap();
            let Some(sid) = Self::auth_session_id(&st, auth_bearer) else {
                return (
                    401,
                    "{\"error\":{\"code\":\"unauthorized\",\"message\":\"Invalid agent token\"}}"
                        .to_string(),
                );
            };
            if method == "DELETE" {
                if let Some(mut s) = st.sessions.remove(&sid) {
                    s.revoked = true;
                    if let Some(w) = s.writer.take() {
                        w.send_close(1000, "Dex disconnected");
                    }
                }
                return (200, "{\"revoked\":true}".to_string());
            }
            if method == "PATCH" {
                if let Ok(parsed) = json::parse(body_str) {
                    if let Some(g) = parsed.get("grants") {
                        if let Some(s) = st.sessions.get_mut(&sid) {
                            s.grants.inspect =
                                g.get("inspect").and_then(|v| v.as_bool()).unwrap_or(true);
                            s.grants.edit =
                                g.get("edit").and_then(|v| v.as_bool()).unwrap_or(s.grants.edit);
                            s.grants.execute = g
                                .get("execute")
                                .and_then(|v| v.as_bool())
                                .unwrap_or(s.grants.execute);
                            if let Some(w) = &s.writer {
                                let mut gm = Json::obj();
                                gm.insert("type", Json::Str("grants".into()));
                                gm.insert("grants", s.grants.to_json());
                                let _ = w.send_text(&gm.to_string());
                            }
                        }
                    }
                }
            }
            let summary = st.sessions.get(&sid).map(|s| s.summary()).unwrap_or(Json::Null);
            return (200, summary.to_string());
        }
        (
            404,
            "{\"error\":{\"code\":\"not_found\",\"message\":\"Unknown bridge endpoint\"}}"
                .to_string(),
        )
    }

    fn auth_session_id(st: &BrokerInner, bearer: Option<&str>) -> Option<String> {
        let tok = bearer?;
        if !tok.starts_with("dxb_") {
            return None;
        }
        let h = sha256_hex(tok.as_bytes());
        let now = now_ms();
        for s in st.sessions.values() {
            if !s.revoked && s.expires_at > now && s.agent_hash == h {
                return Some(s.id.clone());
            }
        }
        None
    }

    fn handle_ws_upgrade(
        &self,
        mut stream: TcpStream,
        full_path: &str,
        headers: &HashMap<String, String>,
    ) {
        let ticket = full_path
            .split_once("ticket=")
            .map(|(_, r)| r.split('&').next().unwrap_or(""))
            .unwrap_or("");
        let ws_key = headers
            .get("sec-websocket-key")
            .map(|s| s.as_str())
            .unwrap_or("");

        let ticket_sid = {
            let mut st = self.inner.lock().unwrap();
            st.diag.upgrade_attempts += 1;
            let h = sha256_hex(ticket.as_bytes());
            let now = now_ms();
            match st.tickets.remove(&h) {
                Some((sid, exp)) if exp > now => {
                    st.diag.accepted_upgrades += 1;
                    st.diag.last_event = "ws_upgraded".to_string();
                    sid
                }
                _ => {
                    st.diag.last_event = "ws_ticket_rejected".to_string();
                    send_http_json(&mut stream, 403, "{\"error\":{\"code\":\"upgrade_ticket_rejected\"}}");
                    return;
                }
            }
        };

        if ws_key.is_empty() {
            send_http_json(&mut stream, 400, "{\"error\":{\"code\":\"missing_ws_key\"}}");
            return;
        }

        let accept = ws_accept_key(ws_key);
        let handshake = format!(
            "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {}\r\n\r\n",
            accept
        );
        if stream.write_all(handshake.as_bytes()).is_err() {
            return;
        }
        let _ = stream.set_read_timeout(Some(Duration::from_secs(60)));
        let Ok(write_clone) = stream.try_clone() else {
            return;
        };
        let writer = WsWriter::new(write_clone);

        let mut authed_sid: Option<String> = None;
        let mut conn_id = String::new();

        loop {
            let event = match read_ws_message(&mut stream) {
                Ok(ev) => ev,
                Err(_) => break,
            };
            match event {
                WsEvent::Close => break,
                WsEvent::Ping(p) => {
                    let _ = writer.send_pong(&p);
                }
                WsEvent::Pong => {}
                WsEvent::Text(raw) => {
                    let Ok(msg) = json::parse(&raw) else {
                        break;
                    };
                    let mtype = msg.get("type").and_then(|v| v.as_str()).unwrap_or("");
                    if authed_sid.is_none() {
                        if mtype != "hello" {
                            writer.send_close(1008, "Expected hello");
                            break;
                        }
                        let tok = msg.get("token").and_then(|v| v.as_str());
                        let sid_msg = msg.get("sessionId").and_then(|v| v.as_str()).unwrap_or("");
                        let mut st = self.inner.lock().unwrap();
                        let Some(found_sid) = Self::auth_session_id(&st, tok) else {
                            writer.send_close(1008, "Unauthorized");
                            break;
                        };
                        if found_sid != ticket_sid || found_sid != sid_msg {
                            writer.send_close(1008, "Session mismatch");
                            break;
                        }
                        let catalog = st.tool_catalog_json.clone();
                        let Some(s) = st.sessions.get_mut(&found_sid) else {
                            break;
                        };
                        let mut cmds = Vec::new();
                        let cap_arr = msg
                            .get("capabilities")
                            .and_then(|c| c.as_arr().or_else(|| c.get("commands").and_then(|x| x.as_arr())));
                        if let Some(arr) = cap_arr {
                            for item in arr {
                                let cname = item
                                    .as_str()
                                    .or_else(|| item.get("name").and_then(|n| n.as_str()));
                                if let Some(n) = cname {
                                    if tools::find_wire_tool(n).is_some() {
                                        cmds.push(n.to_string());
                                    }
                                }
                            }
                        }
                        s.capabilities = cmds;
                        s.tool_controls = msg
                            .get("toolControls")
                            .and_then(|v| v.as_bool())
                            .unwrap_or(false);
                        if s.tool_controls {
                            s.paused = msg.get("paused").and_then(|v| v.as_bool()).unwrap_or(false);
                            s.disabled_tools.clear();
                            if let Some(arr) = msg.get("disabledTools").and_then(|v| v.as_arr()) {
                                for d in arr {
                                    if let Some(dn) = d.as_str() {
                                        s.disabled_tools.insert(dn.to_string());
                                    }
                                }
                            }
                        }
                        conn_id = uuidv4();
                        s.connection_id = Some(conn_id.clone());
                        s.writer = Some(writer.clone());
                        s.blocked = false;

                        let mut ready = Json::obj();
                        ready.insert("type", Json::Str("ready".into()));
                        ready.insert("version", Json::Num(PROTOCOL_VERSION as f64));
                        ready.insert("sessionId", Json::Str(s.id.clone()));
                        ready.insert("grants", s.grants.to_json());
                        ready.insert("expiresAt", Json::Str(iso_utc(s.expires_at)));
                        if s.tool_controls {
                            ready.insert("tools", catalog);
                        }
                        let _ = writer.send_text(&ready.to_string());
                        Self::pump_locked(s);
                        st.diag.authenticated_connections += 1;
                        st.diag.last_event = "ws_authenticated".to_string();
                        authed_sid = Some(found_sid);
                    } else {
                        let sid = authed_sid.as_ref().unwrap();
                        if mtype == "ping" {
                            let _ = writer.send_text("{\"type\":\"pong\"}");
                        } else if mtype == "pong" {
                            continue;
                        } else if mtype == "tool_policy" {
                            let rev = msg.get("revision").and_then(|v| v.as_i64()).unwrap_or(1);
                            let mut st = self.inner.lock().unwrap();
                            if let Some(s) = st.sessions.get_mut(sid) {
                                s.paused = msg.get("paused").and_then(|v| v.as_bool()).unwrap_or(false);
                                s.disabled_tools.clear();
                                if let Some(arr) = msg.get("disabledTools").and_then(|v| v.as_arr()) {
                                    for d in arr {
                                        if let Some(dn) = d.as_str() {
                                            s.disabled_tools.insert(dn.to_string());
                                        }
                                    }
                                }
                            }
                            let mut ack = Json::obj();
                            ack.insert("type", Json::Str("tool_policy_ack".into()));
                            ack.insert("revision", Json::Num(rev as f64));
                            let _ = writer.send_text(&ack.to_string());
                        } else if mtype == "result" {
                            let cid = msg.get("id").and_then(|v| v.as_str()).unwrap_or("");
                            let ok = msg.get("ok").and_then(|v| v.as_bool()).unwrap_or(false);
                            let mut st = self.inner.lock().unwrap();
                            if let Some(s) = st.sessions.get_mut(sid) {
                                if let Some(cmd) = s.commands.get_mut(cid) {
                                    if matches!(cmd.state.as_str(), "claimed" | "outcome_unknown")
                                        && cmd.connection_id.as_deref() == Some(conn_id.as_str())
                                    {
                                        cmd.state = if ok { "completed".into() } else { "failed".into() };
                                        cmd.result = msg.get("result").cloned();
                                        cmd.error = if ok { None } else { msg.get("error").cloned() };
                                        s.blocked = false;
                                        Self::pump_locked(s);
                                        self.notify.notify_all();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        if let Some(sid) = authed_sid {
            let mut st = self.inner.lock().unwrap();
            if let Some(s) = st.sessions.get_mut(&sid) {
                if s.connection_id.as_deref() == Some(conn_id.as_str()) {
                    s.writer = None;
                    s.connection_id = None;
                    for cmd in s.commands.values_mut() {
                        if cmd.state == "claimed" {
                            cmd.state = "outcome_unknown".into();
                            let mut err = Json::obj();
                            err.insert("code", Json::Str("outcome_unknown".into()));
                            err.insert("message", Json::Str("Dex disconnected after dispatch".into()));
                            cmd.error = Some(err);
                        } else if cmd.state == "queued" {
                            cmd.state = "cancelled".into();
                            let mut err = Json::obj();
                            err.insert("code", Json::Str("disconnected".into()));
                            err.insert("message", Json::Str("Dex disconnected before dispatch".into()));
                            cmd.error = Some(err);
                        }
                    }
                    s.queue.clear();
                    self.notify.notify_all();
                }
            }
        }
    }
}

fn find_subslice(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    haystack.windows(needle.len()).position(|w| w == needle)
}

fn send_http_json(stream: &mut TcpStream, status: u16, body: &str) {
    let reason = match status {
        200 => "OK",
        201 => "Created",
        400 => "Bad Request",
        401 => "Unauthorized",
        403 => "Forbidden",
        404 => "Not Found",
        413 => "Payload Too Large",
        _ => "Error",
    };
    let resp = format!(
        "HTTP/1.1 {} {}\r\nContent-Type: application/json\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
        status,
        reason,
        body.len(),
        body
    );
    let _ = stream.write_all(resp.as_bytes());
    let _ = stream.flush();
}
