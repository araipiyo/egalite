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

### ページ単位で試す新テンプレート（.ehtml）

コントローラーで `self.template_file = 'preview.ehtml'` を指定し、表示用の Hash を返すと、その画面で新エンジンを使えます。通常のファイル探索では従来どおり `.html` が選ばれ、既存の `template_engine:` の設定が適用されます。

```html
<ul>
  <group name="users">
    <li><a href="{{ path }}">{{ name }}</a></li>
  </group>
</ul>
```

この例の表示データは `{users: [{path: '/users/1', name: 'A & B'}]}` です。表示名はブラウザで「A & B」と読み取れます。一覧と POST フォームを使うサンプルは、リポジトリ直下から `bundle exec rackup -s webrick examples/ehtml/config.ru` で起動し、`http://localhost:9292/ehtmlpreview` を開いてください。

- **値と制御構文**　`{{ user.name }}` は Hash の文字列キー・シンボルキーを順にたどります。モデルは表示用の Hash に変換してください。`group` は Hash の配列を繰り返し、各行から外側の値も参照できます。`if`・`unless` は従来の `blank?` に従います。値の不足や未対応の要素は描画時にファイル名と要素パスで確認できます。
- **本文と属性**　通常の文字列は挿入先でエスケープします。タグヘルパーなどが生成した `NonEscapeString` は本文専用です。既存の可変な断片を信頼するため、外部入力は通常の文字列として渡してください。`title` 要素や属性に断片を渡すとエラーになります。`href` とフォームの `action` は `/users/1` のように単一のスラッシュで始まるサイト内パスを使います。
- **フォーム**　値は `<input name="name" value="{{ name }}" />` のように明示します。CSRF 対応コントローラーで有効なセッションがあれば、POST フォームに hidden トークンが付きます。受信側の照合には `protect_from_csrf` または `valid_csrf_request?` を使います。サンプルのフォームは匿名セッションで動きます。
- **試作の範囲**　単一のルート要素と、引用符付き属性・閉じタグを持つ XML 形式で書きます。ルートが `html` のときは HTML5 の doctype を出力します。基本的な本文・リンク・フォーム要素に対応します。旧式の `&=name;` は `{{ name }}` に置き換えてください。include・レイアウト、外部 URL、スクリプトや CSS を含む画面は従来のエンジンで扱えます。メール、404、エラーテンプレートの処理は従来どおりです。

### フォームへの自動埋め込み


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
