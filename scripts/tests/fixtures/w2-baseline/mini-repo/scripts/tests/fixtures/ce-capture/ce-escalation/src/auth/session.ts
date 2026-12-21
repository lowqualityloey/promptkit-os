export interface FixtureSession {
  id: string;
  user: string;
  issuedAt: number;
  expiresAt: number;
  revoked: boolean;
}

export function isExpired(session: FixtureSession, now: number): boolean {
  return session.expiresAt <= now;
}

export function isActive(session: FixtureSession, now: number): boolean {
  return !session.revoked && !isExpired(session, now);
}

export function revoke(session: FixtureSession): FixtureSession {
  return { ...session, revoked: true };
}

export const fixtureSession: FixtureSession = {
  id: "fixture-001",
  user: "fixture-user",
  issuedAt: 1,
  expiresAt: 2,
  revoked: false,
};
