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

    test "offers every shape and eye style the API takes", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      [shapes] = Regex.run(~r/<select id="shape".*?<\/select>/s, body)
      [eyes] = Regex.run(~r/<select id="eyes".*?<\/select>/s, body)

      option_values =
        &(Regex.scan(~r/value="([a-z]+)"/, &1, capture: :all_but_first) |> List.flatten())

      assert option_values.(shapes) ==
               Enum.map(QrCodeGenSvc.Render.Shape.names(), &Atom.to_string/1)

      assert option_values.(eyes) == Enum.map(QrCodeGenSvc.Render.Eyes.names(), &Atom.to_string/1)
    end

    test "offers every caption font the API takes", %{conn: conn} do
      body = conn |> get(~p"/") |> html_response(200)

      [fonts] = Regex.run(~r/<select id="font".*?<\/select>/s, body)
      values = Regex.scan(~r/value="([a-z]+)"/, fonts, capture: :all_but_first) |> List.flatten()

      assert values == Enum.map(QrCodeGenSvc.Font.names(), &Atom.to_string/1)
    end

    test "sends a strict content security policy and browser headers", %{conn: conn} do
      conn = get(conn, ~p"/")

      [csp] = get_resp_header(conn, "content-security-policy")
      assert csp =~ "default-src 'none'"
      assert csp =~ "script-src 'self';"
      assert csp =~ "img-src 'self' blob:"
      assert csp =~ "font-src 'self'"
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

    test "serves the page's fonts and images", %{conn: conn} do
      for {path, type} <- [
            {"/fonts/Pacifico-Regular.woff2", "font/woff2"},
            {"/fonts/Oswald.woff2", "font/woff2"},
            {"/images/starburst.svg", "image/svg+xml"}
          ] do
        conn = get(conn, path)

        assert conn.status == 200, path
        assert [content_type] = get_resp_header(conn, "content-type")
        assert content_type =~ type
        assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
      end
    end

    test "every file the stylesheet and page refer to is served", %{conn: conn} do
      static = Application.app_dir(:qr_code_gen_svc, "priv/static")
      css = File.read!(Path.join(static, "assets/app.css"))
      html = File.read!(Path.join(static, "index.html"))

      paths =
        Regex.scan(~r{url\("(/[^"]+)"\)}, css, capture: :all_but_first) ++
          Regex.scan(~r{(?:href|src)="(/[^"]+)"}, html, capture: :all_but_first)

      assert length(paths) >= 5

      for [path] <- paths do
        assert get(conn, path).status == 200, "#{path} is not served"
      end
    end

    test "the web fonts ship with their licences" do
      fonts = Application.app_dir(:qr_code_gen_svc, "priv/static/fonts")
      assert File.exists?(Path.join(fonts, "LICENSE-Pacifico.txt"))
      assert File.exists?(Path.join(fonts, "LICENSE-Oswald.txt"))
    end

    test "the script's limits match the server's" do
      script = File.read!(Application.app_dir(:qr_code_gen_svc, "priv/static/assets/app.js"))
      assert script =~ "const MAX_BYTES = #{QrCodeGenSvc.Generator.max_bytes()};"
      assert script =~ "const MAX_BYTES_WITH_LOGO = #{QrCodeGenSvc.Generator.max_bytes(:high)};"

      assert script =~
               "const MAX_LOGO_BYTES = #{div(QrCodeGenSvc.Render.Logo.max_bytes(), 1024)} * 1024;"
    end
  end
end
