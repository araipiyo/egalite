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

	<html>
	<body>
	プレースホルダ: &=placeholder;
	
	配列の展開:
	<group name='foo'>
	</group>
	
	if文:
	<if name='bar'>
	</if>
	
	unless文:
	<unless name='bar'>
	</unless>
	
	ネストしたHashもしくはメソッドへのアクセス: &=.hoge.piyo;
	
	include文:
	<include >
	
	</body>
	</html>

### フォームへの自動埋め込み


## セキュリティ対応

### 自動XSS対策機能

テンプレートエンジンは、与えられた文字列を自動でエスケープします。もしエスケープして欲しくないときは、文字列をNonEscapeStringという型にキャストしてからテンプレートエンジンに渡します。

コントローラ内では、このキャストはraw(string)というメソッドで行えます。

### 自動CSRF対策機能

`Egalite::CSRFController` を継承するか、コントローラに `Egalite::CSRFFilter` を include すると、GET・HEAD・OPTIONS 以外のリクエストで、アクションやフィルターを実行する前にセッション固有のトークンを照合します。セッションが無効な場合やトークンが一致しない場合は 403 を返します。GET・HEAD・OPTIONS のアクションは読み取り専用にしてください。

```ruby
egalite = Egalite::Handler.new(
  db: db,
  session_handler: Egalite::SessionSequel,
  template_engine: Egalite::CSRFTemplate
)

class PagesController < Egalite::CSRFController
end
```

フォーム表示時には有効なセッションが必要です。ログイン前のフォームでは、表示する GET アクションで必要に応じて匿名セッションを作成してください。`CSRFTemplate` は送信先が相対 URL（`/settings` など）または未指定の POST フォームに `csrf` hidden フィールドを付けます。JavaScript や JSON API から送信する場合は、表示時のトークンを `X-CSRF-Token` ヘッダーで渡してください。クエリ文字列のトークンは照合対象外です。 別オリジンを示す Origin ヘッダーや Sec-Fetch-Site: cross-site が付いている更新リクエストは 403 になります。

外部送信のフォームには `:nocsrf` を指定できます。レイアウトの `base`、別の送信ボタンの `formaction`、JavaScript などで送信先を変更する場合も、外部に送るフォームでは明示的に `:nocsrf` を指定してください。同一オリジンの絶対 URL を指定しているフォームは相対 URL に変更すると、自動挿入を利用できます。

**既存アプリの移行**　旧バージョンで表示したフォームは再読み込みが必要です。セッション Cookie の値を `csrf` として送っていたコードは、フォームに埋め込まれたトークンを使ってください。自動挿入を利用するフォームでは手書きの空の `csrf` フィールドを削除してください。保護対象のレスポンスには `Cache-Control: private, no-store` が付きます。保護対象のコントローラ、および `CSRFTemplate` を用いるハンドラでは `ControllerCache` が無効になります。更新時に共有キャッシュに残っている旧フォームを削除し、セッション情報を外部送信していた場合は該当セッションを失効させてください。

`SessionSequel` が新たに作成するセッションは、データベースの `mac` 列に32文字を保存します。独自スキーマで列幅を制限している場合は事前に広げてください。既存のセッションは有効期限まで利用できます。`:individual_expire` を有効にすると、読み込み時にも保存された `expire_sec` が適用されます。セッション Cookie は既定で HttpOnly になります。JavaScript から Cookie を読んでいたアプリは、必要な状態をサーバーから明示的に渡すよう変更してください。互換性が必要な間は `session_opts: { httponly: false }` を指定できます。

### 通信・ルーティングの互換性

- `Egalite::HTTP` の HTTPS 接続は証明書チェーンとホスト名を検証します。社内 CA を使う場合は、その CA を実行環境の信頼ストアに登録してください。
- `edit_post` のような HTTP メソッド名を末尾に持つアクションには、対応する HTTP メソッドでアクセスしてください。たとえば編集フォームの送信先は `POST /users/edit` です。
- `static_root` の外へ出るシンボリックリンクへのアクセスは 403 になります。公開するファイルは配信ディレクトリ内に配置してください。
- エラーコンソールでログを確認済みにする操作は、同一オリジンの POST に変更しました。自動化している場合は、管理画面のオリジンを `Origin` ヘッダーに指定してください。

## エラー処理

例外が発生した場合、:error_templateに設定されたHTMLテンプレートを表示します。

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
