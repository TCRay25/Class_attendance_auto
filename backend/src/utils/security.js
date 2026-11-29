const crypto = require('node:crypto');

const JWT_SECRET = process.env.JWT_SECRET || 'gstu_smart_attendance_secret_jwt_key_2026';
const TOKEN_WINDOW_SECONDS = 10; // Rotating challenge token rotates every 10 seconds

/**
 * Password Hashing & Verification
 */
function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString('hex');
  const hash = crypto.createHash('sha256').update(password + salt).digest('hex');
  return { hash, salt };
}

function verifyPassword(password, hash, salt) {
  const computed = crypto.createHash('sha256').update(password + salt).digest('hex');
  return crypto.timingSafeEqual(Buffer.from(computed), Buffer.from(hash));
}

/**
 * Stateless HMAC-SHA256 Token (JWT Equivalent)
 */
function signToken(payload, expiresInSeconds = 86400) {
  const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
  const exp = Math.floor(Date.now() / 1000) + expiresInSeconds;
  const fullPayload = { ...payload, exp };
  const payloadB64 = Buffer.from(JSON.stringify(fullPayload)).toString('base64url');
  const signature = crypto
    .createHmac('sha256', JWT_SECRET)
    .update(`${header}.${payloadB64}`)
    .digest('base64url');
  return `${header}.${payloadB64}.${signature}`;
}

function verifyToken(token) {
  try {
    if (!token || typeof token !== 'string') return null;
    const parts = token.split('.');
    if (parts.length !== 3) return null;
    const [header, payloadB64, signature] = parts;
    const expectedSig = crypto
      .createHmac('sha256', JWT_SECRET)
      .update(`${header}.${payloadB64}`)
      .digest('base64url');

    if (signature !== expectedSig) return null;

    const payload = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    const now = Math.floor(Date.now() / 1000);
    if (payload.exp && payload.exp < now) {
      return null; // Expired
    }
    return payload;
  } catch (err) {
    return null;
  }
}

/**
 * Dynamic Rotating Challenge Token (TOTP-style HMAC-SHA256)
 * Rotates every 10 seconds.
 * Produces:
 * 1. Full cryptographic hex nonce (for QR code scanning)
 * 2. 6-digit alphanumeric short code (for manual fallback entry by students sitting in back rows)
 */
function getWindowCounter(epochMs, windowSeconds = TOKEN_WINDOW_SECONDS) {
  return Math.floor(epochMs / (windowSeconds * 1000));
}

function generateChallengeForCounter(sessionId, secret, counter) {
  const hmac = crypto.createHmac('sha256', secret);
  hmac.update(`${sessionId}:${counter}`);
  const fullDigest = hmac.digest('hex');

  // Derive a 6-character clean alphanumeric code from the first 8 hex characters
  const shortNum = parseInt(fullDigest.substring(0, 8), 16) % 1000000;
  const shortCode = shortNum.toString().padStart(6, '0');

  return {
    counter,
    fullToken: fullDigest,
    shortCode,
    windowSeconds: TOKEN_WINDOW_SECONDS
  };
}

function generateRollingChallenge(sessionId, secret, epochMs = Date.now()) {
  const counter = getWindowCounter(epochMs);
  const challenge = generateChallengeForCounter(sessionId, secret, counter);
  const nextChangeMs = (counter + 1) * TOKEN_WINDOW_SECONDS * 1000;
  const remainingSeconds = Math.max(0, Math.ceil((nextChangeMs - epochMs) / 1000));

  return {
    ...challenge,
    expiresInSeconds: remainingSeconds
  };
}

function verifyRollingChallenge(sessionId, secret, tokenOrShortCode, toleranceWindows = 1, epochMs = Date.now()) {
  if (!tokenOrShortCode) return false;
  const currentCounter = getWindowCounter(epochMs);
  const cleanInput = tokenOrShortCode.trim();

  // Check current window, previous window, and next window to accommodate clock drift (±10s)
  for (let offset = -toleranceWindows; offset <= toleranceWindows; offset++) {
    const candidateCounter = currentCounter + offset;
    const expected = generateChallengeForCounter(sessionId, secret, candidateCounter);

    if (
      cleanInput.toLowerCase() === expected.fullToken.toLowerCase() ||
      cleanInput === expected.shortCode
    ) {
      return { valid: true, matchedCounter: candidateCounter, offset };
    }
  }

  return { valid: false };
}

/**
 * Haversine Distance in Meters
 * Computes great-circle distance between two geographic coordinates
 */
function calculateHaversineDistance(lat1, lon1, lat2, lon2) {
  const R = 6371e3; // Earth radius in meters
  const toRad = deg => (deg * Math.PI) / 180;
  const phi1 = toRad(lat1);
  const phi2 = toRad(lat2);
  const deltaPhi = toRad(lat2 - lat1);
  const deltaLambda = toRad(lon2 - lon1);

  const a =
    Math.sin(deltaPhi / 2) * Math.sin(deltaPhi / 2) +
    Math.cos(phi1) * Math.cos(phi2) * Math.sin(deltaLambda / 2) * Math.sin(deltaLambda / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

  return R * c; // distance in meters
}

/**
 * Anti-Spoofing & Geofence Validator
 */
function validateLocationIntegrity(gpsData, geofence) {
  if (!gpsData) {
    return { valid: false, reason: 'GPS_DATA_MISSING' };
  }

  if (gpsData.is_mock === true) {
    return { valid: false, reason: 'MOCK_LOCATION_DETECTED' };
  }

  const { latitude, longitude, accuracy } = gpsData;
  if (typeof latitude !== 'number' || typeof longitude !== 'number') {
    return { valid: false, reason: 'INVALID_COORDINATES' };
  }

  // Reject readings with absurdly large horizontal inaccuracy (>150m)
  if (accuracy && accuracy > 150) {
    return { valid: false, reason: 'ACCURACY_TOO_LOW', accuracy };
  }

  const distance = calculateHaversineDistance(
    latitude,
    longitude,
    geofence.latitude,
    geofence.longitude
  );

  const allowedRadius = geofence.radius_meters || 120.0;
  if (distance > allowedRadius) {
    return {
      valid: false,
      reason: 'OUTSIDE_GEOFENCE',
      distanceMeters: Math.round(distance),
      allowedRadius
    };
  }

  return { valid: true, distanceMeters: Math.round(distance) };
}

module.exports = {
  hashPassword,
  verifyPassword,
  signToken,
  verifyToken,
  generateRollingChallenge,
  verifyRollingChallenge,
  calculateHaversineDistance,
  validateLocationIntegrity
};
