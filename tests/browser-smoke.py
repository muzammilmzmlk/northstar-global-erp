"""Browser smoke checks for Northstar's unauthenticated entry flow.

Requires Python Playwright and a local Chromium executable. This intentionally
uses a stub Supabase client; it does not claim authenticated ERP E2E coverage.
"""
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
HTML = (ROOT / "index.html").read_text(encoding="utf-8")
HTML = HTML.replace("<script>\nconst SUPABASE_URL", "<script>\nObject.defineProperty(window, 'localStorage', {value: {getItem: () => null, setItem: () => {}, removeItem: () => {}}, configurable: true});\nconst SUPABASE_URL")
SUPABASE_STUB = r"""
window.supabase={createClient:()=>({auth:{
 getSession:async()=>({data:{session:null},error:null}),
 signUp:async()=>({data:{session:null},error:null}),
 signInWithPassword:async()=>({data:{session:null},error:{message:'QA invalid credentials'}}),
 signOut:async()=>({error:null})
}})};
"""


def main():
    with sync_playwright() as p:
        browser = p.chromium.launch(
            headless=True,
            executable_path="/usr/bin/chromium",
            args=["--no-sandbox", "--disable-dev-shm-usage"],
        )
        page = browser.new_page(viewport={"width": 1365, "height": 900})
        page_errors = []
        page.on("pageerror", lambda error: page_errors.append(str(error)))
        page.route(
            "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2",
            lambda route: route.fulfill(
                status=200,
                content_type="application/javascript",
                body=SUPABASE_STUB,
            ),
        )
        page.set_content(HTML, wait_until="domcontentloaded")
        page.wait_for_timeout(150)

        assert page.locator("#authTitle").inner_text() == "Sign in to your workspace"
        assert page.locator("#email").count() == 1
        assert page.locator("#password").count() == 1

        page.locator("#authToggle").click()
        assert page.locator("#authTitle").inner_text() == "Create your ERP account"
        page.locator("#email").fill("qa@example.invalid")
        page.locator("#password").fill("short")
        page.locator("#authSubmit").click()
        assert "at least 8 characters" in page.locator("#loginError").inner_text()

        page.locator("#authToggle").click()
        assert page.locator("#authTitle").inner_text() == "Sign in to your workspace"
        page.locator("#email").fill("qa@example.invalid")
        page.locator("#password").fill("wrong-password")
        page.locator("#authSubmit").click()
        page.wait_for_function("document.querySelector('#loginError')?.textContent.includes('QA invalid credentials')")
        assert page.locator("#authSubmit").is_enabled()

        page.set_viewport_size({"width": 390, "height": 844})
        assert page.locator(".login-card").is_visible()
        assert not page_errors, page_errors
        print("PASS: sign-in screen, sign-up toggle, client-side password validation,")
        print("      authentication error recovery, mobile login visibility, no page errors.")
        print("LIMIT: Supabase is stubbed; authenticated ERP workflows are not tested.")
        browser.close()


if __name__ == "__main__":
    main()
