$LOAD_PATH << File.dirname(__FILE__)
$LOAD_PATH << File.join(File.dirname(__FILE__), '..')

require 'rubygems'
require 'test/unit'
require 'test/unit/rr'
require 'egalite'

require 'rack'
require 'rack/multipart'
require 'rack/test'

require 'setup'

class TestController < Egalite::Controller
  def parameters
    raise "param foo is not bar: #{params[:foo].inspect}" unless params[:foo] == 'bar'
    raise "param array isnt okay: #{params["array"].inspect}" unless params["array"] == ["1","2"] or params["array"] == ["2","1"]
    raise "param hash isnt okay: #{params[:hash].inspect}" unless params[:hash][:a] == '1' and params[:hash][:b] == '2'
    "okay"
  end
  def rack_response
    cookies['sample'] = 'hello world'
    [200, {'Content-Type' => 'text/html', 'Set-Cookie' => 'existing=kept'}, 'legacy body']
  end
  def exception
    raise
  end
  def notfoundtest
    notfound
  end
  def delegatetest
    delegate(:action => :test)
  end
  def test
    "delegated"
  end
  def niltest
    nil
  end
  def ipaddr
    req.ipaddr.to_s
  end
  def accesslog
    @log_values = [1,2,3]
    "accesslog"
  end
  def location
    redirect params[:url]
  end
  private
  def priv
    "private!"
  end
end
class BeforefilterController < TestController
  def before_filter
    case params[:test]
      when /notfound/
        notfound
      when /delegate/
        delegate(:controller => :test,:action => :test)
      when /forbidden/
        false
      else redirect(:action => :test)
    end
  end
end


class T_Handler < Test::Unit::TestCase
  include Rack::Test::Methods

  def app
    Egalite::Handler.new
  end
  def test_rack_response
    response = Rack::MockRequest.new(Rack::Lint.new(app)).get('/test/rack_response')
    assert_equal 200, response.status
    assert_equal 'legacy body', response.body
    assert_equal 'text/html; charset=utf-8', response.headers['content-type']
    assert_equal 'existing=kept', response.headers['set-cookie'].first
    assert_match(/\Asample=hello\+world; path=\/; expires=/, response.headers['set-cookie'].last)
    assert_kind_of Time, response.cookies['sample'].expires
  end
  def test_exception
    $raise_exception = false
    get "/test/exception"
    assert last_response.server_error?
    assert last_response.body =~ /Exception/
  ensure
    $raise_exception = true
  end
  def test_private
    get "/priv"
    assert_no_match /private!/, last_response.body
  end
  def test_parameters
    post("/test/parameters", {'foo' => 'bar', 'hash[a]' => '1', 'hash[b]' => '2', 'array[]' => ['1','2']})
    assert last_response.ok?
    assert last_response.body =~ /okay/
    assert last_response.content_type =~ /text\/html/i
  end
  def test_notfound
    get "/test/notfoundtest"
    assert last_response.not_found?
  end
  def test_delegate
    get "/test/delegatetest"
    assert last_response.ok?
    assert last_response.body =~ /delegated/
  end
  def test_nil
    $raise_exception = false
    get "/test/niltest"
    assert last_response.server_error?
    assert last_response.body =~ /Exception/
    assert last_response.body =~ /nil/
  ensure
    $raise_exception = true
  end
  def test_beforefilter
    get "/beforefilter/niltest"
    assert last_response.redirect?
    assert last_response.headers['location'] == "/beforefilter/test"
    get "/beforefilter/niltest?test=delegate"
    assert last_response.ok?
    assert last_response.body =~ /delegated/
    get "/beforefilter/niltest?test=notfound"
    assert last_response.not_found?
    get "/beforefilter/niltest?test=forbidden"
    assert last_response.forbidden?
  end
  def test_ipaddr
    get "/test/ipaddr"
    assert last_response.ok?
    assert last_response.body =~ /[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/
  end
  def test_redirect
    post "/test/location", {:url => "/test"}
    assert last_response.redirect?
    assert_equal "/test", last_response.headers['location']
    post "/test/location", {:url => "http://example.com/test"}
    assert last_response.redirect?
    assert_equal "http://example.com/test", last_response.headers['location']
    post "/test/location", {:url => "/foo\r\nbar"}
    assert last_response.redirect?
    assert_equal "/foo%0D%0Abar", last_response.headers['location']
  end
  def test_accesslog
    started_at = Time.now.getlocal
    stub.instance_of(Egalite::Request).time { started_at }
    stub(Time).now { started_at + Rational(95, 1_000_000) }
    io = StringIO.new
    Egalite::AccessLogger.io = io
    get("http://localhost/test/accesslog",nil, {'HTTP_REFERER' => 'http://yahoo.com'})
    assert last_response.ok?
    
    io.rewind
    s = io.read
    a = s.chomp.split(/\t/)
    assert_match /\A[0-9-]+T[0-9:]+\+[0-9:]+\z/, a[0]
    assert_equal "127.0.0.1", a[1]
    assert_equal "0.000095", a[2]
    assert_equal "http://localhost/test/accesslog", a[3]
    assert_equal "http://yahoo.com", a[4]
    assert_equal "1", a[5]
    assert_equal "2", a[6]
    assert_equal "3", a[7]
  ensure
    Egalite::AccessLogger.io = nil
  end
end

class T_StaticController < Test::Unit::TestCase
  include Rack::Test::Methods

  def app
    Egalite::Handler.new(:static_root=>'test/static/')
  end
  def test_default_controller
    get "/static/foo"
    assert last_response.ok? == false
    assert last_response.not_found?
    get "/static/../../hoge/hoge/"
    assert last_response.ok? == false
    assert last_response.forbidden?
    get "/static/test.txt"
    assert last_response.ok?
    assert last_response.body =~ /piyo/
  end
end
