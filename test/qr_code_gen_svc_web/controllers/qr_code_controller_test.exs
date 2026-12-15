defmodule QrCodeGenSvcWeb.QrCodeControllerTest do
  use QrCodeGenSvcWeb.ConnCase, async: true

  describe "GET /api/qr-code" do
    test "reports ok and the version", %{conn: conn} do
      assert %{"status" => "ok", "version" => version} =
               conn |> get(~p"/api/qr-code") |> json_response(200)

      assert version == QrCodeGenSvc.version()
    end
  end

  describe "POST /api/qr-code" do
    test "returns an SVG for string data", %{conn: conn} do
      body = conn |> post(~p"/api/qr-code", %{data: "hello"}) |> json_response(200)

      assert %{"format" => "svg", "qr_code" => svg} = body
      assert svg =~ "<svg"
    end

    test "encodes JSON object data instead of crashing", %{conn: conn} do
      body = conn |> post(~p"/api/qr-code", %{data: %{a: 1}}) |> json_response(200)
      assert body["qr_code"] =~ "<svg"
    end

    test "defaults to SVG in JSON, and says the response varies with Accept", %{conn: conn} do
      conn = post(conn, ~p"/api/qr-code", %{data: "hello"})

      assert %{"format" => "svg"} = json_response(conn, 200)
      assert get_resp_header(conn, "vary") == ["accept"]
    end

    test "returns a base64 PNG in JSON when format is png", %{conn: conn} do
      body = conn |> post(~p"/api/qr-code", %{data: "hello", format: "png"}) |> json_response(200)

      assert %{"format" => "png", "qr_code" => encoded} = body
      assert <<0x89, "PNG", _::binary>> = Base.decode64!(encoded)
    end

    test "accepts format svg explicitly", %{conn: conn} do
      body = conn |> post(~p"/api/qr-code", %{data: "hello", format: "svg"}) |> json_response(200)
      assert %{"format" => "svg", "qr_code" => "<svg" <> _} = body
    end

    test "rejects an unknown format", %{conn: conn} do
      for format <- ["gif", "PNG", 5, %{"a" => 1}] do
        conn = post(conn, ~p"/api/qr-code", %{data: "hello", format: format})
        assert %{"error" => "format must be one of: svg, png"} = json_response(conn, 400)
      end
    end

    test "returns the raw PNG for Accept: image/png", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/png")
        |> post(~p"/api/qr-code", %{data: "hello"})

      assert response_content_type(conn, :png) =~ "image/png"
      assert <<0x89, "PNG", _::binary>> = response(conn, 200)
    end

    test "returns the raw SVG for Accept: image/svg+xml", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/svg+xml")
        |> post(~p"/api/qr-code", %{data: "hello"})

      assert ["image/svg+xml"] = get_resp_header(conn, "content-type")
      assert "<svg" <> _ = response(conn, 200)
    end

    test "picks PNG for a browser-style image Accept header", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/avif,image/webp,image/png,image/svg+xml,image/*;q=0.8")
        |> post(~p"/api/qr-code", %{data: "hello"})

      assert <<0x89, "PNG", _::binary>> = response(conn, 200)
    end

    test "returns JSON for Accept: */*", %{conn: conn} do
      conn = conn |> put_req_header("accept", "*/*") |> post(~p"/api/qr-code", %{data: "hello"})
      assert %{"format" => "svg"} = json_response(conn, 200)
    end

    test "allows format and Accept when they agree", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/png")
        |> post(~p"/api/qr-code", %{data: "hello", format: "png"})

      assert <<0x89, "PNG", _::binary>> = response(conn, 200)
    end

    test "rejects format and Accept when they disagree", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/png")
        |> post(~p"/api/qr-code", %{data: "hello", format: "svg"})

      assert %{"error" => "format svg conflicts with Accept: image/png"} =
               json_response(conn, 400)
    end

    test "applies the size limit to PNG too, with a JSON error", %{conn: conn} do
      data = String.duplicate("x", QrCodeGenSvc.Generator.max_bytes() + 1)

      conn =
        conn
        |> put_req_header("accept", "image/png")
        |> post(~p"/api/qr-code", %{data: data})

      assert %{"error" => _} = json_response(conn, 413)
    end

    test "refuses an Accept header it can't satisfy", %{conn: conn} do
      assert_error_sent 406, fn ->
        conn |> put_req_header("accept", "text/html") |> post(~p"/api/qr-code", %{data: "hello"})
      end
    end

    test "adds a caption to SVG in JSON", %{conn: conn} do
      body =
        conn
        |> post(~p"/api/qr-code", %{data: "hello", caption: "Scan for the menu"})
        |> json_response(200)

      assert %{"format" => "svg", "qr_code" => svg} = body
      assert svg =~ ">Scan for the menu</text>"
    end

    test "adds a caption to raw SVG", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/svg+xml")
        |> post(~p"/api/qr-code", %{data: "hello", caption: "Scan me"})

      assert response(conn, 200) =~ ">Scan me</text>"
    end

    test "adds a caption to PNG output too", %{conn: conn} do
      body =
        conn
        |> post(~p"/api/qr-code", %{data: "hello", caption: "x", format: "png"})
        |> json_response(200)

      assert <<0x89, "PNG", _::binary>> = Base.decode64!(body["qr_code"])

      conn =
        build_conn()
        |> put_req_header("accept", "image/png")
        |> post(~p"/api/qr-code", %{data: "hello", caption: "x"})

      assert <<0x89, "PNG", _::binary>> = response(conn, 200)
    end

    test "sets the caption in the font asked for", %{conn: conn} do
      body =
        conn
        |> post(~p"/api/qr-code", %{data: "hello", caption: "Scan me", font: "serif"})
        |> json_response(200)

      assert body["qr_code"] =~ ~s(font-family="'DejaVu Serif', serif")
    end

    test "rejects an unknown font", %{conn: conn} do
      conn = post(conn, ~p"/api/qr-code", %{data: "hello", caption: "x", font: "comic"})
      assert %{"error" => "font must be one of: " <> _} = json_response(conn, 400)
    end

    test "rejects an invalid caption", %{conn: conn} do
      conn = post(conn, ~p"/api/qr-code", %{data: "hello", caption: "two\nlines"})
      assert %{"error" => "caption must be a single line of text"} = json_response(conn, 400)
    end

    test "includes the version in JSON responses, SVG and PNG", %{conn: conn} do
      for format <- ["svg", "png"] do
        body = conn |> post(~p"/api/qr-code", %{data: "hi", format: format}) |> json_response(200)
        assert body["version"] == QrCodeGenSvc.version()
      end
    end

    test "sends x-app-version on raw images and on errors", %{conn: conn} do
      raw = conn |> put_req_header("accept", "image/png") |> post(~p"/api/qr-code", %{data: "hi"})
      error = post(conn, ~p"/api/qr-code", %{})

      for resp <- [raw, error] do
        assert get_resp_header(resp, "x-app-version") == [QrCodeGenSvc.version()]
      end
    end

    test "rejects a request without data", %{conn: conn} do
      assert %{"error" => _} = conn |> post(~p"/api/qr-code", %{}) |> json_response(400)
    end

    test "rejects empty data", %{conn: conn} do
      assert %{"error" => _} = conn |> post(~p"/api/qr-code", %{data: ""}) |> json_response(400)
    end

    test "accepts data at the size limit", %{conn: conn} do
      data = String.duplicate("x", QrCodeGenSvc.Generator.max_bytes())

      assert %{"qr_code" => _} =
               conn |> post(~p"/api/qr-code", %{data: data}) |> json_response(200)
    end

    test "returns 413 when data is over the size limit", %{conn: conn} do
      data = String.duplicate("x", QrCodeGenSvc.Generator.max_bytes() + 1)
      assert %{"error" => _} = conn |> post(~p"/api/qr-code", %{data: data}) |> json_response(413)
    end

    test "refuses a body over the parser limit with 413", %{conn: conn} do
      body = Jason.encode!(%{data: String.duplicate("x", 100_000)})

      assert_error_sent 413, fn ->
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/qr-code", body)
      end
    end

    test "refuses multipart bodies", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "multipart/form-data; boundary=b")
        |> post(
          ~p"/api/qr-code",
          "--b\r\nContent-Disposition: form-data; name=\"data\"\r\n\r\nhi\r\n--b--\r\n"
        )

      assert %{"error" => _} = json_response(conn, 400)
    end

    test "does not turn request keys into atoms", %{conn: conn} do
      key = "unseen_key_#{System.unique_integer([:positive])}"
      post(conn, ~p"/api/qr-code", %{"data" => "x", key => 1})
      assert_raise ArgumentError, fn -> String.to_existing_atom(key) end
    end
  end

  describe "POST /api/qr-code with a style" do
    @logo "test/support/fixtures/logo.png" |> File.read!() |> Base.encode64()

    test "draws the code in the style", %{conn: conn} do
      style = %{
        shape: "connected",
        eyes: "circle",
        gradient: ["#1a237e", "#880e4f"],
        background: "#fff8e1",
        logo: @logo
      }

      body = conn |> post(~p"/api/qr-code", %{data: "hello", style: style}) |> json_response(200)

      assert %{"format" => "svg", "qr_code" => svg} = body
      assert svg =~ "qrcgs-fill-1a237e-880e4f"
      assert svg =~ ~s(fill="#fff8e1")
      assert svg =~ "data:image/png;base64,"
    end

    test "returns the raw SVG for Accept: image/svg+xml", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/svg+xml")
        |> post(~p"/api/qr-code", %{data: "hello", style: %{shape: "dots"}})

      assert response_content_type(conn, :svg) =~ "image/svg+xml"
      assert response(conn, 200) =~ "<svg"
    end

    test "an empty style is the default, and works for PNG", %{conn: conn} do
      body =
        conn
        |> post(~p"/api/qr-code", %{data: "hello", format: "png", style: %{}})
        |> json_response(200)

      assert %{"format" => "png"} = body
    end

    test "works for PNG too", %{conn: conn} do
      conn =
        conn
        |> put_req_header("accept", "image/png")
        |> post(~p"/api/qr-code", %{data: "hello", style: %{shape: "dots", logo: @logo}})

      assert response_content_type(conn, :png) =~ "image/png"
      assert <<0x89, "PNG", _::binary>> = response(conn, 200)
    end

    test "reports what is wrong with a style", %{conn: conn} do
      for {style, message} <- [
            {"dots", "style must be an object"},
            {%{shape: "star"}, "style.shape must be one of: square, dots, rounded, connected"},
            {%{color: "#eeeeee"},
             "#eeeeee has too little contrast with the background #ffffff (1.2:1, needs 4.5:1)"},
            {%{logo: Base.encode64("GIF89a")}, "style.logo must be a PNG or JPEG image"},
            {%{size: 3}, "unknown style field: size"}
          ] do
        conn = post(conn, ~p"/api/qr-code", %{data: "hello", style: style})
        assert %{"error" => ^message} = json_response(conn, 400)
      end
    end

    test "a logo lowers the data limit, and the 413 says so", %{conn: conn} do
      data = String.duplicate("x", 1300)

      assert %{"qr_code" => _} =
               conn |> post(~p"/api/qr-code", %{data: data}) |> json_response(200)

      conn = post(conn, ~p"/api/qr-code", %{data: data, style: %{logo: @logo}})
      assert %{"error" => "data is longer than 1273 bytes"} = json_response(conn, 413)
    end
  end
end
