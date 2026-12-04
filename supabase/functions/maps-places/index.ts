// Supabase Edge Function: maps-places
//
// Securely proxies Google Places Text Search & Reverse Geocoding using a server
// secret (`GOOGLE_MAPS_SERVER_KEY`), preventing API key exposure in the client.
// Only authenticated Admin users may invoke it.

import { createClient } from 'npm:@supabase/supabase-js@2';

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

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) return json({ error: 'Missing Authorization header.' }, 401);

    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const mapsKey = Deno.env.get('GOOGLE_MAPS_SERVER_KEY');

    if (!supabaseUrl || !anonKey) {
      return json({ error: 'Supabase environment not configured.' }, 500);
    }
    if (!mapsKey) {
      return json(
        { error: 'GOOGLE_MAPS_SERVER_KEY is not configured in Supabase secrets.' },
        501,
      );
    }

    const supabase = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });

    const { data: profile, error: profileErr } = await supabase.rpc('get_my_profile');
    if (profileErr || !profile || profile.role !== 'admin') {
      return json({ error: 'Admin access is required.' }, 403);
    }

    const body = await req.json();
    const action = body?.action ?? 'search';

    if (action === 'reverse' && body?.lat != null && body?.lon != null) {
      const url = `https://maps.googleapis.com/maps/api/geocode/json?latlng=${encodeURIComponent(String(body.lat))},${encodeURIComponent(String(body.lon))}&key=${encodeURIComponent(mapsKey)}`;
      const res = await fetch(url);
      const data = await res.json();
      const first = data?.results?.[0];
      return json({
        address: first?.formatted_address ?? '',
        place_id: first?.place_id ?? '',
      });
    }

    const query = String(body?.query ?? '').trim();
    if (!query) return json({ results: [] });

    const url = `https://maps.googleapis.com/maps/api/place/textsearch/json?query=${encodeURIComponent(query)}&key=${encodeURIComponent(mapsKey)}`;
    const res = await fetch(url);
    const data = await res.json();
    const results = (data?.results ?? []).slice(0, 6).map((r: any) => ({
      name: r.name ?? '',
      address: r.formatted_address ?? '',
      place_id: r.place_id ?? '',
      latitude: r.geometry?.location?.lat ?? 0,
      longitude: r.geometry?.location?.lng ?? 0,
    }));

    return json({ results });
  } catch (err) {
    return json({ error: err instanceof Error ? err.message : String(err) }, 500);
  }
});
