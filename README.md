# Egalite

Egaliteは、Ruby用のウェブアプリケーションフレームワークです。自社用に使っているフレームワークですが、使う人の利便性などを考えてオープンソースにしてgemで公開しています。

添付ライブラリ等の説明:
* [メール送信ライブラリ](sendmail.md)
* [管理画面作成ツール](htmlbuilder.md)

## 開発環境

Ruby 3.4 と Rack 3.2 以降の Rack 3 を使用します。開発用の Ruby のバージョンは `.ruby-version` に記載しています。

```sh
bundle install
bundle exec ruby run_test.rb
bundle exec rake build
```

サンプルをポート 5000 で起動するには、リポジトリのルートから次を実行します。

```sh
cd examples/simple
bundle exec ruby run_webrick.rb
```

ローカルでサンプルの例外メッセージとバックトレースをブラウザーに表示するには、起動時に `EGALITE_SHOW_EXCEPTION=1` を指定します。

Rack 3 ではレスポンスヘッダー名を小文字で渡し、複数の Cookie は `set-cookie` の配列として返します。アプリケーションが WEBrick を起動する場合は `rackup` と `webrick` を依存関係に追加し、`Rackup::Handler::WEBrick` を使用してください。

## 概要

いわゆるMVC構造のフレームワークです。O/RマッパーとしてはSequelを使うことを想定しています。モデルはSequelをそのまま使いますので、本ドキュメントでは言及しません。

ビューは、独自のテンプレートエンジンを使用しており、HTMLからコードをなるべく廃するという思想で作っています。

コントローラは、メソッドの戻り値のみによって結果を返すようになっており、HTTPに対する処理の流れとして違和感がない作りになっています。

自動でXSSやCSRFを防ぐための機構を持っています。

## コントローラーの基本

	class FooController < Egalite::Controller
	  def bar(id)
	    "#{id}ですよ"
	  end
	end

このようなアクションは/foo/bar/<id>のURLで呼び出され、引数としてidが引き渡されます。出力としては文字列がそのままtext/htmlのcontent-typeで出力されます。

### デフォルトコントローラーとデフォルトアクション

	class DefaultController < Egalite::Controller
	  def get
	  end
	end

このアクションは他のコントローラーで引っかけられなかったすべてのアクセスを引き取ります。実際のURLパスはreq.pathというメソッドで取得できます。

### HEAD リクエスト

HEAD で呼び出せるアクションが見つからない場合は、GET と同じルーティングでアクションを探します。レスポンスにはステータスとヘッダーを返し、ボディは送信しません。アクションやフィルターから `req.rack_request.request_method` を参照すると、フォールバックした場合も `HEAD` が返ります。

これまで HEAD が 404 だった URL も、GET に対応していれば GET アクションが実行されます。従来どおり 404 を返したい場合や、HEAD で GET アクションを実行したくない場合は、対象のコントローラーに専用のアクションを定義してください。デフォルトアクションなら `head`、`show_get` のようなメソッド別アクションなら `show_head` を定義します。404 を返すには、そのアクションから `notfound` を返します。

### コントローラーの戻り値

コントローラーは戻り値として、Hash, Array, Stringを返すことができます。

Stringを返した場合は、通常のHTMLとして出力します。

Arrayを返した場合は、Rackの標準的な出力形式として扱います。たとえば `[200, {"content-type" => "text/html"}, ["hoge"]]` は、HTTPステータスコード、レスポンスヘッダー、レスポンスボディを指定します。

Hashを返した場合は、テンプレートエンジンにHashが引き渡され、テンプレートにある対応するプレースホルダにHashの内容が埋め込まれます。Hashの代わりにSequelのモデルインスタンスを渡すこともできます。

### params

URL以外で引き渡されるパラメーター(クエリパラメータやPOSTパラメータ)はparamsというメソッド経由で参照することができます。paramsというメソッドはパラメーターの格納されたHashを返します。

	class FooController < Egalite::Controller
	  def post(id)
	    "#{params[:hoge]}: #{id}"
	  end
	end

このコントローラーが定義されている場合、/foo/524にhoge=piyoというパラメータでPOSTでアクセスした場合、出力として"piyo: 524"という文字列が出力されます。

## コントローラーのより複雑な使い方

### Cookie

コントローラーの `cookies` で受信した Cookie を読み取れます。レスポンスに発行するのは、アクションやセッション処理が代入または変更した Cookie です。

以前は受信した Cookie を読み取るだけで有効期限が更新される場合がありました。その更新に依存する場合は、`cookies['theme'] = cookies['theme']` のように対象の Cookie に明示的に代入してください。元の Cookie にパスやドメインを指定している場合は、再発行時にも同じ属性を指定してください。

過去に増えた Cookie を削除するときは、発行時と同じパス・ドメインを指定してください。`Rack::Utils.delete_set_cookie_header` にブラウザーに保存された名前をそのまま渡すと、削除用のヘッダー値を作れます。

### フック (filter)

	class MainPages < Egalite::Controller
	  def before_filter
	  end
	end

### アクセス制御イディオム

## ビューの基本

### 既存の画面をそのまま使う

標準の `.html` では、今までどおり `&=name;` と書けます。`&=` と末尾の `;` の間に、コントローラーが返した Hash のキーを指定します。たとえば `{name: 'A & B'}` を返して `<p>&=name;</p>` と書くと、ブラウザーには **A & B** と表示されます。設定変更やテンプレートの一括置換は不要です。

### 本文・属性・リンクで同じ値を使うとどうなる？

従来の `.html` は、`&=...;` の位置に通常の文字列を入れるとき、一律に HTML エスケープします。`.ehtml` は先にタグと属性を読み取るので、値を入れる場所に応じて、エスケープに加えて値の種類やリンク先も確認できます。これは旧記法の `&=value;` と新記法の `{{ value }}` の両方で有効です。

| 同じ文字列 `A & B` を渡す場所 | `.ehtml` での結果 |
| --- | --- |
| 本文 `<p>{{ value }}</p>` | HTML ソースは `<p>A &amp; B</p>`。画面には「A & B」と表示される |
| 属性 `<p title="{{ value }}">…</p>` | HTML ソースは `title="A &amp; B"`。ツールチップには「A & B」と表示される |
| リンク先 `<a href="{{ value }}">詳細</a>` | サイト内パスの条件を満たさないため、描画時にエラーになる |

たとえばリンクの表示名を誤って `href` に渡すと、その場で気づけます。リンク先として `/users?q=a&sort=name` を渡せば、HTML には `href="/users?q=a&amp;sort=name"` と出力されます。フォームの `action` にも同じ検証が働きます。検索語などを URL に組み込むときは、アプリ側でクエリの値を URL エンコードしてからパスを渡してください。

タグヘルパーで作った HTML 断片も、本文ではタグとして表示でき、属性値や `<title>` の中に渡すとエラーになります。JavaScript や CSS の中への埋め込みはサポートしていません。本文に名前を表示するだけの既存画面はそのまま使えます。表示名・リンク先・HTML 断片を一緒に扱う画面では、`.ehtml` に切り替えると、これらの取り違えを検出できます。

### 一画面だけ .ehtml に切り替える

たとえば、プロフィール画面だけで新しいエンジンを使いたいときは、そのアクションでファイル名を指定します。

```ruby
class ProfileController < Egalite::Controller
  def get
    self.template_file = 'profile.ehtml'
    {name: 'A & B', user: {city: '京都'}}
  end
end
```

テンプレートディレクトリ（既定は `pages/`）に `profile.ehtml` を置きます。次の例は、一つの画面で旧記法と新記法を混ぜて使っています。

```html
<p title="&=name;">&=name;さんは {{ user.city }} に住んでいます。</p>
```

表示は「A & Bさんは 京都 に住んでいます。」です。本文と `title` 属性の `A & B` は、HTML ソースではどちらも `A &amp; B` になります。

### &=name; と {{ name }} はどう使い分ける？

| やりたいこと | 従来の `.html`（標準エンジン） | `.ehtml` |
| --- | --- | --- |
| 名前を表示する | `&=name;` | `&=name;` と `{{ name }}` のどちらも使える |
| 入れ子の Hash から市名を表示する | `&=.user.city;` | `&=.user.city;` または `{{ user.city }}` |
| 渡し忘れたキーに気づきたい | `&=name;` は空文字になる | `&=name;` は空文字。新記法の `{{ name }}` はファイル名・要素の位置・キーを含むエラーになる |
| `{{ name }}` と書いた場合 | その文字がそのまま表示される | Hash の `name` の値が表示される |

**移行中は既存の `&=...;` を残せます。** 新しく書く箇所で、キーの渡し忘れやタイプミスを早く見つけたいときは `{{ ... }}` が便利です。`{{ name }}` の前後の空白は任意です。キーが存在して値が `nil` なら、どちらの記法も空文字になります。

旧記法の先頭のドットには意味があります。`&=.user.city;` は `user` の中の `city` をたどり、`&=user.city;` は **`user.city` という一つのキー** を探します。新記法の `{{ user.city }}` は入れ子をたどります。`.ehtml` はどちらの記法でも文字列キー・シンボルキーの Hash を読み取ります。従来の画面でオブジェクトのメソッドを呼んでいた箇所は、アクション側で表示用の値を Hash にまとめてください。

### 一覧・リンク・フォームを書く

`group` の中では各行の Hash を参照します。`{users: [{path: '/users/1', name: '山田'}]}` を渡すと、次のテンプレートで「山田」がプロフィールへのリンクになります。

```html
<ul>
  <group name="users">
    <li><a href="&=path;">{{ name }}</a></li>
  </group>
</ul>
```

- **フォーム**　入力値には `<input name="name" value="&=name;" />` も `<input name="name" value="{{ name }}" />` も使えます。`method="post"` や `name="name"` は固定の文字列で書きます。CSRF 対応コントローラーに有効なセッションがあれば POST フォームにトークンが付きます。受信時は `protect_from_csrf` または `valid_csrf_request?` で照合します。
- **条件とファイル形式**　`<if name="shown">` と `<unless name="shown">` は従来の `blank?` に従います。`.ehtml` はルートを一つにし、属性値を引用符で囲み、`<input />` のようにタグを閉じます。include・レイアウト、外部 URL、スクリプト・CSS が必要な画面は引き続き `.html` で運用できます。既存の独自エンジン、メール、404、エラー画面の選択方法は従来どおりです。

実際に試すには、リポジトリ直下で `bundle exec rackup -s webrick examples/ehtml/config.ru` を実行し、`http://localhost:9292/ehtmlpreview` を開いてください。表示名に `A & B` を入力して送信すると、本文とフォームの両方で結果を確認できます。

## セキュリティ対応

### 自動XSS対策機能

テンプレートエンジンは、与えられた文字列を自動でエスケープします。もしエスケープして欲しくないときは、文字列をNonEscapeStringという型にキャストしてからテンプレートエンジンに渡します。

コントローラ内では、このキャストはraw(string)というメソッドで行えます。

### CSRF トークンの発行と照合

`Egalite::CSRFController` を継承するか `Egalite::CSRFFilter` を include すると、既存のセッションからフォーム用トークンを発行できます。**既定ではアプリ側で照合するアクションを選びます。** 継承や include だけで POST が拒否されることはありません。

#### アクション内で明示的に照合する

更新処理の前に `valid_csrf_request?` を呼び、失敗したらその場で応答を返します。共通の `before_filter` で使う場合は、失敗時に `false` を返すと Egalite が 403 を返します。

```ruby
class SettingsController < Egalite::CSRFController
  def edit_post
    return [403, {}, []] unless valid_csrf_request?
    # ここで設定を保存する
    redirect action: :show
  end
end
```

照合時には、POST・PUT・PATCH・DELETE などの更新リクエストに有効なセッションとトークンが必要です。トークンはフォーム本文の `csrf` または `X-CSRF-Token` ヘッダーで渡します。クエリ文字列は照合対象外です。別オリジンの `Origin` や `Sec-Fetch-Site: cross-site` が付いた更新リクエストも照合に失敗します。GET・HEAD・OPTIONS のアクションは読み取り専用にしてください。

#### コントローラー単位で自動照合する

```ruby
class PaymentsController < Egalite::CSRFController
  protect_from_csrf except: :callback_post
end
```

`protect_from_csrf` を宣言すると、該当するリクエストを `before_filter` とアクションの前に照合し、失敗時には 403 を返します。全アクションを対象にする場合は引数を省略します。方針はサブクラスにも継承されます。サブクラスで宣言し直すと、そのクラスの除外リストに置き換わります。

`except:` には実際に呼ばれる Ruby メソッド名を指定します。たとえば外部決済サービスからブラウザが `POST /payments/callback` に戻り、`callback_post` が実行される場合は上の例の指定になります。複数なら配列を渡せます。除外した戻り先では、決済サービスの署名や取引と結び付けた state など、そのサービスの方式で通知を検証してください。

#### 既存フォームとログイン処理の移行

- **旧トークンを比較している場合**　フォームの値は `session.sstr` から導出した HMAC に変わりました。`params[:csrf] == session.sstr` は一致しなくなるため、`valid_csrf_request?` に置き換えてください。`protect_from_csrf` を宣言したアクションでは二重の照合は不要です。独自画面ではコントローラー内の `csrf_token`、コントローラー外では `Egalite::CSRFFilter.token_for(session)` でフォーム用の値を取得できます。
- **ログイン POST で初めてセッションを作る場合**　照合を有効にすると、最初の POST には比較元のセッションがなく失敗します。ログインフォームを表示する GET で `session.create unless session.sstr` を実行し、表示したフォームからトークンを送ってください。
- **フォームへの自動挿入**　ハンドラーに `session_handler: Egalite::SessionSequel` と `template_engine: Egalite::CSRFTemplate` を設定すると、送信先が相対 URL または未指定の POST フォームに hidden フィールドが付きます。同一オリジンの絶対 URL は相対 URL に直してください。手書きの空の `csrf` フィールドは削除します。外部へのフォームや、レイアウトの `base`、ボタンの `formaction`、JavaScript などで外部へ送信先を切り替えるフォームには `:nocsrf` を指定してください。
- **更新時**　共有キャッシュの旧フォームを削除し、開いているフォームを再読み込みしてください。旧フォームから外部にセッション情報を送っていた場合は、該当セッションを失効させてください。

#### ページごとの Cache-Control

CSRF 対応コントローラーが処理した応答には、既定で `Cache-Control: private, no-store` が付きます。ページごとに変更するには、アクションの Rack 応答に `Cache-Control` を指定します。通常のテンプレートを返すアクションでは、次のように `after_filter` でヘッダーを設定できます。

```ruby
def after_filter(response)
  response[1]['cache-control'] = 'private, max-age=60' if req.action_method == 'help_get'
  super(response)
end
```

トークンや利用者ごとの内容を含むページは共有キャッシュに公開しないでください。これには別のコントローラーからフォームを取り込むページも含まれます。このヘッダーの指定はブラウザ・プロキシ向けです。サーバー側の `ControllerCache` は引き続き、CSRF 対応コントローラーと `CSRFTemplate` を使うハンドラーでは無効です。

#### セッション Cookie とデータベース

`SessionSequel` が新たに作成するセッションは、データベースの `mac` 列に32文字を保存します。独自スキーマで列幅を制限している場合は事前に広げてください。既存のセッションは有効期限まで利用できます。`:individual_expire` を有効にすると、読み込み時にも保存された `expire_sec` が適用されます。セッション Cookie は既定で HttpOnly になります。JavaScript から Cookie を読んでいたアプリは、必要な状態をサーバーから明示的に渡すよう変更してください。互換性が必要な間は `session_opts: { httponly: false }` を指定できます。

### 通信・ルーティングの互換性

- `Egalite::HTTP` の HTTPS 接続は証明書チェーンとホスト名を検証します。社内 CA を使う場合は、その CA を実行環境の信頼ストアに登録してください。
- `edit_post` のような HTTP メソッド名を末尾に持つアクションには、対応する HTTP メソッドでアクセスしてください。対象の接尾辞は `_get`、`_head`、`_post`、`_put`、`_patch`、`_delete`、`_options` です。たとえば `edit_post` は `POST /users/edit` で呼べます。GET で `/users/edit_post` を開いてもこのアクションは実行されず、ほかに一致するルートがなければ 404 です。HEAD から GET へのフォールバックは引き続き利用できます。
- `static_root` の外へ出るシンボリックリンクへのアクセスは 403 になります。公開するファイルは配信ディレクトリ内に配置してください。
- エラーコンソールでログを確認済みにする操作は、同一オリジンの POST に変更しました。自動化している場合は、管理画面のオリジンを `Origin` ヘッダーに指定してください。

## エラー処理

Egalite のエラー処理と `ErrorLogger.catch_exception` が捕捉する範囲は `StandardError` と `SecurityError` です。捕捉した例外は、設定に従ってログに記録し、`:error_template` の HTML を表示します。`LoadError` や `NotImplementedError` は Rack ミドルウェアまたはアプリサーバーに伝播します。これらを独自のログやエラーページで扱っていた場合は、必要な例外を呼び出し元で個別に処理してください。

このテンプレートには:exception_log_tableが指定されている場合は、記録されたエラーログ番号がlogidとして埋め込まれます。これによりシステムエラー時のユーザからの問い合わせに迅速に対応することができるようになります。

Egalite::UserErrorまたはEgalite::SystemErrorという例外が送出された場合には、その中のmessageがテンプレートにmessageとして埋め込まれます。これにより簡易的にユーザーにエラーメッセージを表示することができます。

UserError例外はエラーログに記録されません。

UserError例外発生時には、テンプレートにusererror => trueが引き渡されます。

## モジュール

### キャッシュモジュール

バージョン1.1.0よりキャッシュモジュールが追加されました。以下のようにして、コントローラーの出力結果をキャッシュすることができます。

	class HogeController < Egalite::Controller
	  include Egalite::ControllerCache
	  
	  # キャッシュするアクションを指定
	  #   expireは秒単位
	  cache_action :cache, :expire => 1 
	end

現時点ではキャッシュデータの格納先はRDBMSに限られます。将来的にはmemcachedなどにも対応する予定です。

RDBMSでのテーブル定義は以下の通り。

	CREATE TABLE controller_cache (
	  id SERIAL PRIMARY KEY,
	  inner_path TEXT NOT NULL,
	  language TEXT,
	  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
	  content TEXT NOT NULL
	);

### 多言語化モジュール

多言語化モジュールを利用することにより、ウェブサイトを多言語化することができます。

多言語化を利用するさいは、アプリケーションの起動時に以下のようにして多言語化の設定を行います。

	Egalite::M17N::Translation.load(File.join(File.dirname(__FILE__),'m17n.txt'))
	Egalite::M17N::Translation.allow_content_negotiation = true
	Egalite::M17N::Translation.user_default_lang = 'en'

コントローラーでは、以下のようにして多言語化フィルタを導入します。フィルタのチェーンを保つために継承して使用すると良いでしょう。

	include Egalite::M17N::Filters

翻訳文章はm17n.txtに記載します。

HTMLテンプレートに記載された文章や画像はm17n.txtに記述するだけで、コントローラーには一切手を加えることなく多言語化が可能です。

## リリースノート

### 1.5

UserErrorとSystemError例外が追加されました。これによりユーザにエラーメッセージを容易に表示できます。

:error_template_fileが追加されました。ファイル名を指定するだけでエラーテンプレートが読み込まれるようになります。

### 1.5.1

Egalite::ErrorLogger.catch_exception(sendmail) {}が追加されました。これを使うと、任意のブロックで発生した例外をキャッチして、管理者へのメール送信やログの出力を行います。重要なエラーが発生する可能性がある場所への利用に適しています。

## 1.5.6

Sendmailに添付ファイルを送信するためのメソッド二つが追加されました。send_with_uploaded_filesとsend_multipartです。send_with_uploaded_filesは、HTMLフォームで送信されたファイルを指定するだけでそのまま送信することができます。

testがRuby 2.1で動くようになり、Ruby 1.8.7では動かなくなりました。
