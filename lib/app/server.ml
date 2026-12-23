(** Dream サーバーの組み立て。

    どの Port を誰が実装するか ({!Composition_root}) も、Driver のインスタンス ([store]) も
    ここでは知らない。リクエストの計算を包む [wrap] を受け取るだけ。

    {2 なぜ [Lwt_direct.spawn] の中で被せるのか}

    OCaml 5 のエフェクトハンドラは「スタックに積まれている間」だけ有効で、Lwt の [let*] をまたげない。 [let*]
    は「ここで待つ」ように見えて実際は「続きをコールバックとして予約して、いったん抜ける」命令なので、
    ハンドラを被せたブロックは予約だけして畳まれてしまい、続きの中の [perform] は [Effect.Unhandled] になる。

    [Lwt_direct] はこれをエフェクトで解決する。[await] は「予約して抜ける」のではなく
    「中断して、再開されたら続きから走る」だけなので、スタックは崩れない。[await] が投げるエフェクトは (マッチしないので)
    下のハンドラを素通りして [spawn] のハンドラへ届き、継続の再開時に [Effect.Deep]
    のハンドラは自分を再インストールする。結果として、

    - REST 層のハンドラは好きなだけ [Lwt_direct.await] してよい
    - Gateway が本物の非同期 I/O をしてもよい
    - それでいて Port の語彙に [Lwt.t] は出てこない

    という三つが同時に成り立つ。ハンドラを [spawn] の{b 中}に置くことだけが条件で、 外に置くと (promise を返して抜けてしまうので)
    従来どおり壊れる。 *)

(** [wrap] は {!Composition_root.handler} を部分適用したもの。 *)
let app ~wrap request =
  Lwt_direct.spawn @@ fun () ->
  wrap @@ fun () -> Lwt_direct.await (User_api_rest.Router.handle request)
