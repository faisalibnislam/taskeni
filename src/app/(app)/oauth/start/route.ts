import { NextResponse, type NextRequest } from "next/server";

/*
 * Where the apps start "Continue with Google" (the Mac's default browser, the iPhone/iPad sign-in
 * sheet): iOS names the first address in its "Taskeni wants to use … to sign in" prompt, so the
 * browser opens here (app.taskeni.app) and is forwarded to the backend's OAuth start. Only that backend, and only its
 * /api/auth/signin/<provider> pages, so this can't be used to bounce people elsewhere.
 */
export function GET(req: NextRequest) {
  const backend = process.env.NEXT_PUBLIC_CONVEX_SITE_URL;
  const raw = req.nextUrl.searchParams.get("u");
  if (!backend || !raw) return new NextResponse("Missing sign-in address.", { status: 400 });
  let target: URL;
  try {
    target = new URL(raw);
  } catch {
    return new NextResponse("That sign-in address isn't valid.", { status: 400 });
  }
  if (target.origin !== new URL(backend).origin || !/^\/api\/auth\/signin\/[a-z0-9-]+$/.test(target.pathname)) {
    return new NextResponse("That sign-in address isn't allowed.", { status: 400 });
  }
  return NextResponse.redirect(target, 302);
}
