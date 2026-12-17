import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

function base64Url(input: Uint8Array | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
}

function pemBytes(pem: string): Uint8Array {
  const clean = pem.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  const binary = atob(clean);
  return Uint8Array.from(binary, (char) => char.charCodeAt(0));
}

async function getGoogleAccessToken(serviceAccount: Record<string, string>): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64Url(JSON.stringify({
    iss: serviceAccount.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const unsigned = header + "." + claims;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemBytes(serviceAccount.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned),
  ));
  const assertion = unsigned + "." + base64Url(signature);
  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const result = await response.json();
  if (!response.ok || !result.access_token) {
    console.error("Google OAuth token request failed", result.error ?? response.status);
    throw new Error("Firebase authorization is not configured correctly");
  }
  return result.access_token as string;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    }});
  }
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return json({ error: "Unauthorized" }, 401);

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const firebaseJson = Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON");
    if (!anonKey || !serviceRoleKey || !firebaseJson) {
      console.error("Push function secrets are incomplete");
      return json({ error: "Push notifications are not configured on the server yet" }, 503);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: authData, error: authError } = await userClient.auth.getUser();
    if (authError || !authData.user) return json({ error: "Unauthorized" }, 401);
    const senderId = authData.user.id;

    const body = await req.json();
    const type = body.type;
    let recipientId: string;
    let title: string;
    let messageBody: string;
    let data: Record<string, string>;
    let channelId: string;

    if (type === "message" && typeof body.message_id === "string") {
      const { data: message, error: messageError } = await userClient
        .from("direct_messages")
        .select("id, conversation_id, sender_id, content")
        .eq("id", body.message_id)
        .maybeSingle();
      if (messageError || !message || message.sender_id !== senderId) {
        return json({ error: "Message not found" }, 404);
      }
      const { data: conversation, error: conversationError } = await userClient
        .from("direct_conversations")
        .select("user_one, user_two")
        .eq("id", message.conversation_id)
        .maybeSingle();
      if (conversationError || !conversation ||
          ![conversation.user_one, conversation.user_two].includes(senderId)) {
        return json({ error: "Conversation not found" }, 404);
      }
      recipientId = conversation.user_one === senderId ? conversation.user_two : conversation.user_one;
      const { data: profile } = await userClient.from("profiles")
        .select("display_name, username").eq("id", senderId).maybeSingle();
      title = profile?.display_name || (profile?.username ? "@" + profile.username : "DiscYou");
      const messageContent = String(message.content ?? "Новое сообщение");
      if (messageContent.startsWith("photo:")) {
        messageBody = "Вам отправили фотографию";
      } else if (messageContent.startsWith("video:")) {
        messageBody = "Вам отправили видео";
      } else if (messageContent.startsWith("audio:")) {
        messageBody = "Вам отправили голосовое сообщение";
      } else if (messageContent.startsWith("file:")) {
        const fileName = messageContent.substring(5).split("|")[1] ?? "Файл";
        messageBody = "Файл: " + fileName.slice(0, 150);
      } else {
        messageBody = messageContent.slice(0, 180);
      }
      data = { type: "message", conversation_id: message.conversation_id, message_id: message.id };
      channelId = "discyou_messages";
    } else if (type === "call" && typeof body.call_id === "string") {
      const { data: call, error: callError } = await userClient
        .from("call_signals")
        .select("id, conversation_id, caller_id, callee_id, call_type, status")
        .eq("id", body.call_id)
        .maybeSingle();
      if (callError || !call || call.caller_id !== senderId || call.status !== "ringing") {
        return json({ error: "Call not found" }, 404);
      }
      recipientId = call.callee_id;
      const { data: profile } = await userClient.from("profiles")
        .select("display_name, username").eq("id", senderId).maybeSingle();
      const callerName = profile?.display_name || (profile?.username ? "@" + profile.username : "Пользователь DiscYou");
      const isVideo = call.call_type === "video";
      title = isVideo ? "Входящий видеозвонок" : "Входящий аудиозвонок";
      messageBody = callerName + (isVideo ? " звонит вам по видео" : " звонит вам");
      data = { type: "call", call_id: call.id, conversation_id: call.conversation_id };
      channelId = "discyou_incoming_calls";
    } else {
      return json({ error: "Unsupported notification request" }, 400);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: registrations, error: tokenError } = await admin
      .from("push_tokens").select("token").eq("user_id", recipientId);
    if (tokenError) throw tokenError;
    if (!registrations?.length) return json({ ok: true, sent: 0 });

    const serviceAccount = JSON.parse(firebaseJson) as Record<string, string>;
    const accessToken = await getGoogleAccessToken(serviceAccount);
    const projectId = serviceAccount.project_id;
    if (!projectId) throw new Error("Firebase service account is missing project_id");

    let sent = 0;
    const invalidTokens: string[] = [];
    for (const registration of registrations) {
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
        {
          method: "POST",
          headers: {
            "Authorization": "Bearer " + accessToken,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: registration.token,
              notification: { title, body: messageBody },
              data,
              android: {
                priority: "HIGH",
                ttl: type === "call" ? "60s" : "86400s",
                notification: {
                  channel_id: channelId,
                  sound: "default",
                  priority: "MAX",
                },
              },
            },
          }),
        },
      );
      const result = await response.json().catch(() => ({}));
      if (response.ok) {
        sent++;
      } else {
        const errorCode = result?.error?.details?.[0]?.errorCode ?? result?.error?.status;
        console.error("FCM send failed", errorCode ?? response.status);
        if (errorCode === "UNREGISTERED") {
          invalidTokens.push(registration.token);
        }
      }
    }
    if (invalidTokens.length) {
      await admin.from("push_tokens").delete().in("token", invalidTokens);
    }
    return json({ ok: true, sent });
  } catch (error) {
    console.error("Push notification error", error instanceof Error ? error.message : error);
    return json({ error: "Unable to send push notification" }, 500);
  }
});
