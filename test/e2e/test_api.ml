module Store = User_api_driver.Memory.User_store

(** lwt_direct 6.0.0 のデッドロック回避。

    [Lwt_direct.spawn] は本体をキューに積み、[Lwt_main] の enter フックで走らせる。ところが
    [Lwt_main.run] のループは

    {v
      enter フック実行           (ここで spawn の本体が走り、promise が解決する)
      should_block = (paused_count () = 0)
      Lwt_engine.iter should_block
      poll して解決済みなら返る
    v}

    という順序で、[should_block] をフックの{b 後}に計算する。await せずに終わるタスクだと キューが空になるため
    lwt_direct 側の [Lwt.pause] 挿入も働かず、[should_block] が true のまま [Lwt_engine.iter]
    に入る。待つべき I/O が何も無い [Dream.test] では、ここで永久に止まる。

    実サーバー ([Dream.run]) ではソケットがあるので起き上がれる (実測で 100 リクエスト・最遅 1.1ms、停止なし)。
    止まるのはソケットの無いこのテストだけなので、リクエストごとに pause をひとつ仕込んで [should_block] を false
    にする。上流が直ったら消してよい。 *)
let unblock_lwt_main server request =
  ignore (Lwt.pause () : unit Lwt.t);
  server request

(** [Dream.test] は handler をソケット無しで走らせる。bin/main.ml と同じ
    {!User_api_app.Server.app} と composition root をそのまま使うので、ルーティング・JSON パース・Port
    の束縛漏れ (書き忘れは実行時の [Effect.Unhandled]) ・HTTP ステータスまでここで踏む。

    [Dream.run] が付け足す分 ([Dream.logger] や builtins ミドルウェア) は通らないので、そこの確認にはならない。
    本番相当の E2E は別途、アプリと依存を実際に起動して外から叩く形で行う前提。 *)
let with_server f =
  let store = Store.create () in
  f
    (unblock_lwt_main
       (Dream.test
          (User_api_app.Server.app ~wrap:(fun th ->
               User_api_app.Composition_root.handler ~store th))))

let read response =
  ( Dream.status_to_int (Dream.status response),
    Lwt_main.run (Dream.body response) )

let post server path body =
  read
    (server
       (Dream.request ~method_:`POST ~target:path
          ~headers:[ ("Content-Type", "application/json") ]
          body))

let get server path =
  read (server (Dream.request ~method_:`GET ~target:path ""))

let check_status ~msg ~expected (status, _) =
  Alcotest.check' Alcotest.int ~msg ~expected ~actual:status

let check_body ~msg ~expected (_, body) =
  Alcotest.check' Alcotest.string ~msg ~expected ~actual:body

let nymphium = {|{"name":"nymphium","email":"nymphium@example.com"}|}

let test_register () =
  with_server @@ fun server ->
  let response = post server "/users" nymphium in
  check_status ~msg:"201 Created" ~expected:201 response;
  check_body ~msg:"採番された id が返る"
    ~expected:{|{"id":1,"name":"nymphium","email":"nymphium@example.com"}|}
    response

let test_register_duplicated () =
  with_server @@ fun server ->
  ignore (post server "/users" nymphium);
  let response =
    post server "/users" {|{"name":"another","email":"nymphium@example.com"}|}
  in
  check_status ~msg:"409 Conflict" ~expected:409 response;
  check_body ~msg:"理由が返る" ~expected:{|{"error":"email already exists"}|}
    response

let test_register_invalid () =
  with_server @@ fun server ->
  check_status ~msg:"name が空なら 400" ~expected:400
    (post server "/users" {|{"name":"","email":"a@example.com"}|});
  check_body ~msg:"email が不正なら 400" ~expected:{|{"error":"invalid email"}|}
    (post server "/users" {|{"name":"nymphium","email":"nope"}|});
  check_status ~msg:"壊れた JSON なら 400" ~expected:400 (post server "/users" "{")

let test_get () =
  with_server @@ fun server ->
  ignore (post server "/users" nymphium);
  let response = get server "/users/1" in
  check_status ~msg:"200 OK" ~expected:200 response;
  check_body ~msg:"登録したユーザーが返る"
    ~expected:{|{"id":1,"name":"nymphium","email":"nymphium@example.com"}|}
    response

let test_get_missing () =
  with_server @@ fun server ->
  check_status ~msg:"未登録なら 404" ~expected:404 (get server "/users/999");
  check_status ~msg:"数値でない id は 400" ~expected:400 (get server "/users/abc")

let test_health () =
  with_server @@ fun server ->
  let response = get server "/health" in
  check_status ~msg:"200 OK" ~expected:200 response;
  check_body ~msg:"ok が返る" ~expected:{|{"status":"ok"}|} response

let test_unknown_route () =
  with_server @@ fun server ->
  let response = get server "/nope" in
  check_status ~msg:"知らないパスは 404" ~expected:404 response;
  (* Dream.router 既定の 404 は JSON ではないので、catch-all ルートが効いていることを確かめる。 *)
  check_body ~msg:"エラーも JSON で返る" ~expected:{|{"error":"route not found"}|}
    response

let () =
  Alcotest.run "e2e"
    [
      ( "POST /users",
        [
          Alcotest.test_case "登録できる" `Quick test_register;
          Alcotest.test_case "メール重複は 409" `Quick test_register_duplicated;
          Alcotest.test_case "不正な入力は 400" `Quick test_register_invalid;
        ] );
      ( "GET /users/:id",
        [
          Alcotest.test_case "取得できる" `Quick test_get;
          Alcotest.test_case "見つからない" `Quick test_get_missing;
        ] );
      ( "その他",
        [
          Alcotest.test_case "GET /health" `Quick test_health;
          Alcotest.test_case "未定義のルート" `Quick test_unknown_route;
        ] );
    ]
