require 'test/unit'
require 'egalite'
require 'setup'

class HeadfallbackController < Egalite::Controller
  def get
    send_data('本文', 'text/plain; charset=utf-8')
  end

  def verb_get
    [200, {'x-request-method' => req.rack_request.request_method}, ['response']]
  end

  def stream_get
    body = req.rack_request.env.fetch('egalite.test_body')
    [200, {'content-type' => 'text/plain'}, body]
  end
end

class HeadexplicitController < Egalite::Controller
  def get
    'GET response'
  end

  def head
    [202, {'x-action' => 'head'}, ['HEAD response']]
  end

  def hidden_get
    'GET response'
  end

  def hidden_head
    notfound
  end
end

class T_Head < Test::Unit::TestCase
  def setup
    routes = %w[headfallback headexplicit].flat_map do |name|
      [
        Egalite::Route.new([[:controller_fix, name], [:action]]),
        Egalite::Route.new([[:controller_fix, name]])
      ]
    end
    app = Egalite::Handler.new(routes: routes)
    @request = Rack::MockRequest.new(Rack::Lint.new(Rack::ContentLength.new(app)))
  end

  def test_head_uses_get_headers_without_a_body
    get = @request.get('/headfallback')
    head = @request.head('/headfallback')
    assert_equal 200, get.status
    assert_equal get.status, head.status
    assert_equal get.headers, head.headers
    assert_equal '6', head.headers['content-length']
    assert_equal '', head.body
  end

  def test_head_uses_named_get_action_with_original_request_method
    response = @request.head('/headfallback/verb')
    assert_equal 200, response.status
    assert_equal 'HEAD', response.headers['x-request-method']
    assert_equal '', response.body
  end

  def test_head_prefers_explicit_head_action
    response = @request.head('/headexplicit')
    assert_equal 202, response.status
    assert_equal 'head', response.headers['x-action']
    assert_equal '', response.body
  end

  def test_head_closes_a_stream_without_enumerating_it
    stream = Object.new
    def stream.each
      raise 'HEAD enumerated the response body'
    end
    body = Rack::BodyProxy.new(stream) {}

    response = @request.head('/headfallback/stream', 'egalite.test_body' => body)
    assert_equal 200, response.status
    assert_equal '', response.body
    assert_nil response.headers['content-length']
    assert_predicate body, :closed?
  end

  def test_head_keeps_an_explicit_notfound_response
    assert_equal 200, @request.get('/headexplicit/hidden').status
    response = @request.head('/headexplicit/hidden')
    assert_equal 404, response.status
    assert_equal '', response.body
  end

  def test_head_returns_notfound_without_a_matching_route
    response = @request.head('/missing')
    assert_equal 404, response.status
    assert_equal '', response.body
  end
end
