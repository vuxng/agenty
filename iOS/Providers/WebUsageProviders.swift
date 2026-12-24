import Foundation
import UsageCore

struct ClaudeWebProvider: UsageProvider {
    let id: ProviderID = .claude

    func fetch() async throws(UsageError) -> UsageSnapshot {
        let payload = try await run("""
            const orgsResp = await fetch("https://claude.ai/api/organizations", {credentials:"include", headers:{Accept:"application/json"}});
            if (orgsResp.status === 401 || orgsResp.status === 403) return JSON.stringify({error:"expired", status: orgsResp.status});
            if (!orgsResp.ok) return JSON.stringify({error:"http", status: orgsResp.status});
            const orgs = await orgsResp.json();
            const list = Array.isArray(orgs) ? orgs : (orgs.organizations || []);
            const org = list.find(o => (o.capabilities || []).includes("chat")) || list[0];
            if (!org) return JSON.stringify({error:"notLoggedIn"});
            const usageResp = await fetch(`https://claude.ai/api/organizations/${org.uuid}/usage`, {credentials:"include", headers:{Accept:"application/json"}});
            if (usageResp.status === 401 || usageResp.status === 403) return JSON.stringify({error:"expired", status: usageResp.status});
            if (usageResp.status === 429) return JSON.stringify({error:"rateLimited", status: 429});
            if (!usageResp.ok) return JSON.stringify({error:"http", status: usageResp.status});
            const usage = await usageResp.json();
            return JSON.stringify({
              plan: org.rate_limit_tier || org.billing_type || org.name || null,
              email: org.email || null,
              usage
            });
            """)
        try throwIfNeeded(payload)
        guard let usage = payload["usage"],
              let data = try? JSONSerialization.data(withJSONObject: usage) else {
            throw .unexpectedFormat("claude usage missing")
        }
        let windows = try ClaudeUsageParser.windows(from: data)
        let plan = payload["plan"] as? String
        return UsageSnapshot(provider: .claude, plan: plan, windows: windows, credits: nil, fetchedAt: Date(),
                             accountEmail: payload["email"] as? String)
    }
}

struct CodexWebProvider: UsageProvider {
    let id: ProviderID = .codex

    func fetch() async throws(UsageError) -> UsageSnapshot {
        let payload = try await run("""
            const sessionResp = await fetch("https://chatgpt.com/api/auth/session", {credentials:"include", headers:{Accept:"application/json"}});
            if (sessionResp.status === 401 || sessionResp.status === 403) return JSON.stringify({error:"expired"});
            const session = await sessionResp.json().catch(() => ({}));
            if (!session.accessToken) return JSON.stringify({error:"notLoggedIn"});
            const usageResp = await fetch("https://chatgpt.com/backend-api/wham/usage", {
              credentials:"include",
              headers:{Accept:"application/json", Authorization: "Bearer " + session.accessToken}
            });
            if (usageResp.status === 401 || usageResp.status === 403) return JSON.stringify({error:"expired"});
            if (usageResp.status === 429) return JSON.stringify({error:"rateLimited"});
            if (!usageResp.ok) return JSON.stringify({error:"http", status: usageResp.status});
            const usage = await usageResp.json();
            if (session.user && session.user.email) usage.email = session.user.email;
            return JSON.stringify({usage});
            """)
        try throwIfNeeded(payload)
        guard let usage = payload["usage"],
              let data = try? JSONSerialization.data(withJSONObject: usage) else {
            throw .unexpectedFormat("codex usage missing")
        }
        return try CodexWhamUsageMapper.snapshot(from: data, fetchedAt: Date())
    }
}

struct GrokWebProvider: UsageProvider {
    let id: ProviderID = .grok
    let minimumInterval: Duration = .seconds(300)

    func fetch() async throws(UsageError) -> UsageSnapshot {
        let payload = try await run("""
            const headers = {Accept:"application/json"};
            let resp = await fetch("https://grok.com/rest/grok/credits", {credentials:"include", headers});
            if (resp.status === 404 || resp.status === 405) {
              resp = await fetch("https://grok.com/rest/app-chat/billing", {credentials:"include", headers});
            }
            if (resp.status === 401 || resp.status === 403) return JSON.stringify({error:"expired"});
            if (resp.ok) {
              const usage = await resp.json().catch(() => null);
              if (usage) return JSON.stringify({usage});
            }
            const grpc = await fetch("https://grok.com/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig", {
              method: "POST",
              credentials: "include",
              headers: {"content-type":"application/json", Accept:"application/json", "x-grpc-web":"1"},
              body: JSON.stringify({exclude_legacy_monthly_usage:false})
            });
            if (grpc.status === 401 || grpc.status === 403) return JSON.stringify({error:"expired"});
            if (!grpc.ok) return JSON.stringify({error:"http", status: grpc.status});
            const text = await grpc.text();
            try { return JSON.stringify({usage: JSON.parse(text)}); }
            catch { return JSON.stringify({error:"format", detail: text.slice(0, 80)}); }
            """)
        try throwIfNeeded(payload)
        guard let usage = payload["usage"] else { throw .unexpectedFormat("grok usage missing") }
        guard let data = try? JSONSerialization.data(withJSONObject: usage) else {
            throw .unexpectedFormat("grok usage missing")
        }
        if let snap = try? GrokBillingMapper.snapshot(from: data, fetchedAt: Date()) {
            return snap
        }
        return try Self.snapshotFromLooseJSON(data, fetchedAt: Date())
    }

    private static func snapshotFromLooseJSON(_ data: Data, fetchedAt: Date) throws(UsageError) -> UsageSnapshot {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw .unexpectedFormat("grok usage is not JSON")
        }
        let config = root["config"] as? [String: Any] ?? root
        let used = (config["creditUsagePercent"] as? NSNumber)?.doubleValue
            ?? (root["usedPercent"] as? NSNumber)?.doubleValue
        guard let used else { throw .unexpectedFormat("grok config has no creditUsagePercent") }
        let period = config["currentPeriod"] as? [String: Any]
        let end = (period?["end"] as? String) ?? (config["billingPeriodEnd"] as? String)
        let resetsAt = end.flatMap(parseISO8601)
        let weekly = (period?["type"] as? String) == "USAGE_PERIOD_TYPE_WEEKLY"
        let plan = root["subscription_tier"] as? String ?? root["plan"] as? String
        return UsageSnapshot(
            provider: .grok, plan: plan,
            windows: [UsageWindow(kind: weekly ? .weekly : .billingPeriod, usedPercent: used, resetsAt: resetsAt)],
            credits: nil, fetchedAt: fetchedAt
        )
    }
}

struct OpenCodeWebProvider: UsageProvider {
    let id: ProviderID = .opencode
    let minimumInterval: Duration = .seconds(300)

    func fetch() async throws(UsageError) -> UsageSnapshot {
        let payload = try await run("""
            const orgsResp = await fetch("https://opencode.ai/console/api/orgs", {credentials:"include", headers:{Accept:"application/json"}});
            if (orgsResp.status === 401 || orgsResp.status === 403) return JSON.stringify({error:"expired"});
            if (!orgsResp.ok) return JSON.stringify({error:"http", status: orgsResp.status});
            const orgsBody = await orgsResp.json();
            const orgs = Array.isArray(orgsBody) ? orgsBody : (orgsBody.orgs || orgsBody.data || []);
            const org = orgs[0];
            if (!org) return JSON.stringify({error:"notLoggedIn"});
            const orgId = org.id || org.workspaceID || org.workspaceId;
            const statusResp = await fetch("https://opencode.ai/console/api/go/status", {
              credentials:"include",
              headers:{Accept:"application/json", "x-org-id": orgId}
            });
            if (statusResp.status === 401 || statusResp.status === 403) return JSON.stringify({error:"expired"});
            if (statusResp.status === 404) return JSON.stringify({error:"noPlan"});
            if (!statusResp.ok) return JSON.stringify({error:"http", status: statusResp.status});
            const status = await statusResp.json();
            return JSON.stringify({status, name: org.name || org.workspaceName || null});
            """)
        try throwIfNeeded(payload)
        guard let status = payload["status"],
              let data = try? JSONSerialization.data(withJSONObject: status) else {
            throw .unexpectedFormat("OpenCode Go status missing")
        }
        return try OpenCodeGoStatusMapper.snapshot(from: data, fetchedAt: Date(), workspaceName: payload["name"] as? String)
    }
}

private func run(_ script: String) async throws(UsageError) -> [String: Any] {
    let provider: ProviderIDKey
    if script.contains("claude.ai") { provider = .claude }
    else if script.contains("chatgpt.com") { provider = .codex }
    else if script.contains("grok.com") { provider = .grok }
    else { provider = .opencode }
    do {
        let data = try await WebSessionClient.shared.evaluateJSON(provider, script: script)
        guard let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw UsageError.unexpectedFormat("session response")
        }
        return dict
    } catch let error as UsageError {
        throw error
    } catch {
        throw .network(retryAfter: nil)
    }
}

private func throwIfNeeded(_ payload: [String: Any]) throws(UsageError) {
    switch payload["error"] as? String {
    case "notLoggedIn": throw .notLoggedIn
    case "expired": throw .tokenExpired
    case "noPlan": throw .noPlan
    case "rateLimited": throw .rateLimited(retryAfter: nil)
    case "http": throw .network(retryAfter: nil)
    case "format": throw .unexpectedFormat(payload["detail"] as? String ?? "session format")
    default: break
    }
}
