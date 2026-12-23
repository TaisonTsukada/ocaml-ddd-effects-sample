(** Dream のレスポンスを組み立てる小物。

    promise を返す [Dream.json] ではなく同期版の [Dream.response] を使う。REST 層が同期の計算で
    あり続けること自体が、Port の effect を composition root まで届かせる条件になっている
    ({!User_api_app.Server} の説明を参照)。 *)

let json ~status body =
  Dream.response ~status
    ~headers:[ ("Content-Type", "application/json") ]
    (Yojson.Safe.to_string body)

let message ~status text =
  json ~status (Dto.Error.yojson_of_t { Dto.Error.error = text })

(** 境界のパース失敗 (400)。 *)
let error e =
  let status, dto = Dto.Error.to_http e in
  json ~status (Dto.Error.yojson_of_t dto)

let not_found what = message ~status:`Not_Found (what ^ " not found")
let conflict what = message ~status:`Conflict (what ^ " already exists")
