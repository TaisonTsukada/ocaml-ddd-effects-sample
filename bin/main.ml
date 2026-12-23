let () =
  (* Driver のインスタンス化 = 実行環境の決定。ここから下は effect 越しに使われる。 *)
  let store = User_api_driver.Memory.User_store.create () in
  (* 結び目: どの Port を誰が実装するかを決めたハンドラでリクエストを包む。
     待ち受けポートは Dream が DREAM_PORT を読む (既定は 8080)。 *)
  Dream.run ~interface:"0.0.0.0"
  @@ Dream.logger
  @@ User_api_app.Server.app ~wrap:(fun th ->
      User_api_app.Composition_root.handler ~store th)
