import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { AccessToken } from "npm:livekit-server-sdk@2";

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405, headers: { "Content-Type": "application/json" },
    });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) throw new Error("Missing authorization");

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const livekitUrl = Deno.env.get("LIVEKIT_URL");
    const apiKey = Deno.env.get("LIVEKIT_API_KEY");
    const apiSecret = Deno.env.get("LIVEKIT_API_SECRET");
    if (!livekitUrl || !apiKey || !apiSecret) {
      return new Response(JSON.stringify({ error: "LiveKit secrets are not configured" }), {
        status: 500, headers: { "Content-Type": "application/json" },
      });
    }

    const supabase = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: userData, error: userError } = await supabase.auth.getUser();
    if (userError || !userData.user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401, headers: { "Content-Type": "application/json" },
      });
    }

    const body = await req.json();
    const channelId = body.channel_id;
    if (typeof channelId === "string") {
      const { data: channel, error: channelError } = await supabase
        .from("channels")
        .select("id")
        .eq("id", channelId)
        .maybeSingle();
      if (channelError || !channel) {
        return new Response(JSON.stringify({ error: "Voice room not found or access denied" }), {
          status: 403, headers: { "Content-Type": "application/json" },
        });
      }
      const roomName = "discyou-voice-" + channel.id;
      const voiceToken = new AccessToken(apiKey, apiSecret, {
        identity: userData.user.id,
        ttl: "15m",
      });
      voiceToken.addGrant({
        roomJoin: true,
        room: roomName,
        canPublish: true,
        canSubscribe: true,
        canPublishData: true,
      });
      return new Response(JSON.stringify({
        server_url: livekitUrl,
        participant_token: await voiceToken.toJwt(),
        room_name: roomName,
        room_type: "community_voice",
      }), {
        headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
      });
    }

    const callId = body.call_id;
    if (typeof callId !== "string") {
      return new Response(JSON.stringify({ error: "call_id is required" }), {
        status: 400, headers: { "Content-Type": "application/json" },
      });
    }

    const { data: call, error: callError } = await supabase
      .from("call_signals")
      .select("id, conversation_id, caller_id, callee_id, room_name, status")
      .eq("id", callId)
      .maybeSingle();
    if (callError || !call ||
        (call.caller_id !== userData.user.id && call.callee_id !== userData.user.id) ||
        !["ringing", "accepted"].includes(call.status)) {
      return new Response(JSON.stringify({ error: "Call not found or not joinable" }), {
        status: 403, headers: { "Content-Type": "application/json" },
      });
    }

    const token = new AccessToken(apiKey, apiSecret, {
      identity: userData.user.id,
      ttl: "8h",
    });
    token.addGrant({
      roomJoin: true,
      room: call.room_name,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    });

    return new Response(JSON.stringify({
      server_url: livekitUrl,
      participant_token: await token.toJwt(),
      room_name: call.room_name,
    }), {
      headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
    });
  } catch (_error) {
    return new Response(JSON.stringify({ error: "Unable to create call token" }), {
      status: 400, headers: { "Content-Type": "application/json" },
    });
  }
});