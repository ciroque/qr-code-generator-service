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

    test "rejects a caption with PNG output", %{conn: conn} do
      for {accept, params} <- [
            {"application/json", %{data: "hello", caption: "x", format: "png"}},
            {"image/png", %{data: "hello", caption: "x"}}
          ] do
        conn = conn |> put_req_header("accept", accept) |> post(~p"/api/qr-code", params)

        assert %{"error" => "caption is only available for SVG output"} =
                 json_response(conn, 400)
      end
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
end
