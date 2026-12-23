(** Dream のルータで Usecase を呼び分けるだけの小さなルータ。 *)

(** direct スタイルで書いたハンドラを Dream の [handler] に持ち上げる。

    ここは {!User_api_app.Server.app} の [Lwt_direct.spawn] の中で呼ばれるので、 ハンドラの内側では
    [Lwt_direct.await] で promise を待ってよい。待っても composition root の エフェクトハンドラは畳まれない
    ({!User_api_app.Server} 参照)。 *)
let direct handler request = Lwt.return (handler request)

let routes =
  [
    Dream.post "/users"
      (direct (fun request ->
           Handler.Users.register (Lwt_direct.await (Dream.body request))));
    Dream.get "/users/:id"
      (direct (fun request -> Handler.Users.get ~id:(Dream.param request "id")));
    Dream.get "/health" (direct (fun _ -> Handler.Health.get ()));
    Dream.any "/**" (direct (fun _ -> Response.not_found "route"));
  ]

let handle = Dream.router routes
