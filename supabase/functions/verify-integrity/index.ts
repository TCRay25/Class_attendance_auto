// Supabase Edge Function: verify-integrity
//
// The Flutter client sends the Play Integrity Standard token plus the device
// profile. We verify the token with Google, then call the bind_device RPC using
// the caller's JWT so auth.uid() remains the student.
//
// Required secrets:
//   PLAY_INTEGRITY_PACKAGE_NAME    e.g. com.example.gstu_attendence
//   GOOGLE_SERVICE_ACCOUNT_JSON    service-account JSON with Play Integrity API access
//   SUPABASE_URL                   provided by Supabase
//   SUPABASE_ANON_KEY              provided by Supabase

import { createClient } from 'npm:@supabase/supabase-js@2';
import { GoogleAuth } from 'npm:google-auth-library@9';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function hex(bytes: ArrayBuffer): string {
  return Array.from(new Uint8Array(bytes))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) return json({ error: 'Missing Authorization header.' }, 401);

    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const packageName = Deno.env.get('PLAY_INTEGRITY_PACKAGE_NAME');

    if (!supabaseUrl || !anonKey || !packageName) {
      return json({ error: 'Server is not configured for Play Integrity.' }, 500);
    }

    const supabase = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });

    const {
      data: { user },
      error: userError,
    } = await supabase.auth.getUser();

    if (userError || !user) return json({ error: 'Invalid session.' }, 401);

    const body = await req.json();
    const {
      integrity_token: integrityToken,
      fingerprint_hash: fingerprintHash,
      platform,
      model,
      os_version: osVersion,
      device_secret: deviceSecret,
    } = body ?? {};

    if (!integrityToken || !fingerprintHash || !deviceSecret) {
      return json({ error: 'Missing integrity or device fields.' }, 400);
    }

    const credentialsJson = Deno.env.get('GOOGLE_SERVICE_ACCOUNT_JSON');
    if (!credentialsJson) {
      return json({ error: 'Google service account is not configured.' }, 500);
    }

    const auth = new GoogleAuth({
      credentials: JSON.parse(credentialsJson),
      scopes: ['https://www.googleapis.com/auth/playintegrity'],
    });
    const client = await auth.getClient();
    const access = await client.getAccessToken();
    if (!access.token) {
      return json({ error: 'Could not obtain Google access token.' }, 500);
    }

    const response = await fetch(
      `https://playintegrity.googleapis.com/v1/${encodeURIComponent(packageName)}:decodeIntegrityToken`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${access.token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ integrity_token: integrityToken }),
      },
    );

    const decoded = await response.json();
    if (!response.ok) {
      return json(
        {
          error: 'Play Integrity decode failed.',
          details: decoded?.error?.message ?? 'Unknown Google error.',
        },
        403,
      );
    }

    const payload = decoded?.tokenPayloadExternal;
    const requestDetails = payload?.requestDetails ?? {};
    const appIntegrity = payload?.appIntegrity ?? {};
    const deviceIntegrity = payload?.deviceIntegrity ?? {};
    const verdicts: string[] = deviceIntegrity.deviceRecognitionVerdict ?? [];

    if (requestDetails.requestPackageName !== packageName) {
      return json({ error: 'Integrity token package mismatch.' }, 403);
    }
    if (appIntegrity.appRecognitionVerdict !== 'PLAY_RECOGNIZED') {
      return json({ error: 'App is not recognized by Play.' }, 403);
    }
    if (!verdicts.includes('MEETS_DEVICE_INTEGRITY')) {
      return json({ error: 'Device does not meet integrity requirements.' }, 403);
    }

    const expectedHash = hex(
      await crypto.subtle.digest(
        'SHA-256',
        new TextEncoder().encode(
          `${fingerprintHash}:${platform ?? 'android'}:${model ?? 'Unknown device'}`,
        ),
      ),
    );

    if (
      requestDetails.requestHash &&
      requestDetails.requestHash !== expectedHash
    ) {
      return json({ error: 'Integrity request hash mismatch.' }, 403);
    }

    const { data, error } = await supabase.rpc('bind_device', {
      p_fingerprint_hash: fingerprintHash,
      p_platform: platform ?? 'android',
      p_model: model ?? 'Unknown device',
      p_os_version: osVersion ?? 'Unknown OS',
      p_device_secret: deviceSecret,
    });

    if (error) return json({ error: error.message }, 400);
    return json(data ?? { status: 'pending' });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : String(error) }, 500);
  }
});
