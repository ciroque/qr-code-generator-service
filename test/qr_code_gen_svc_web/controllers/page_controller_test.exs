defmodule QrCodeGenSvcWeb.PageControllerTest do
  use QrCodeGenSvcWeb.ConnCase, async: true

  describe "GET /" do
    test "serves the form", %{conn: conn} do
      conn = get(conn, ~p"/")

      assert response_content_type(conn, :html)
      body = html_response(conn, 200)
      assert body =~ ~s(<form id="qr-form")
      assert body =~ ~s(<script src="/assets/app.js" defer></script>)
    end

    test "sends a strict content security policy and browser headers", %{conn: conn} do
      conn = get(conn, ~p"/")

      [csp] = get_resp_header(conn, "content-security-policy")
      assert csp =~ "default-src 'none'"
      assert csp =~ "script-src 'self';"
      assert csp =~ "img-src 'self' blob:"
      assert csp =~ "frame-ancestors 'none'"
      refute csp =~ "unsafe-inline"

      assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
      assert get_resp_header(conn, "referrer-policy") == ["no-referrer"]
    end

    test "has no inline script or style that the policy would block", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      refute body =~ ~r/<script(?![^>]*\bsrc=)[^>]*>/
      refute body =~ "<style"
      refute body =~ ~r/\son[a-z]+=/
      refute body =~ ~r/\sstyle=/
    end
  end

  describe "assets" do
    test "serves the script and stylesheet with nosniff", %{conn: conn} do
      for {path, type} <- [{"/assets/app.js", "javascript"}, {"/assets/app.css", "text/css"}] do
        conn = get(conn, path)

        assert conn.status == 200
        assert [content_type] = get_resp_header(conn, "content-type")
        assert content_type =~ type
        assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
      end
    end

    test "the script's byte limit matches the server's" do
      script = File.read!(Application.app_dir(:qr_code_gen_svc, "priv/static/assets/app.js"))
      assert script =~ "const MAX_BYTES = #{QrCodeGenSvc.Generator.max_bytes()};"
    end
  end
end
