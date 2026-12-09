require 'test/unit'
require 'tmpdir'
require 'egalite'
require 'egalite/auth/basic'
require 'setup'

class VerbcheckController < Egalite::Controller
  def change_post
    'saved'
  end
end

class T_RequestBoundaries < Test::Unit::TestCase
  def test_verb_suffix_matches_request_method
    app = Egalite::Handler.new(routes: [Egalite::Route.new([[:controller], [:action]])])
    request = Rack::MockRequest.new(app)
    assert_equal 200, request.post('/verbcheck/change').status
    assert_equal 200, request.post('/verbcheck/change_post').status
    assert_equal 404, request.get('/verbcheck/change_post').status
  end

  def test_static_files_stay_within_the_configured_directory
    Dir.mktmpdir do |dir|
      root = File.join(dir, 'public')
      Dir.mkdir(root)
      bytes = [0, 255, 13, 10].pack('C*')
      File.binwrite(File.join(root, 'content'), bytes)
      File.symlink('content', File.join(root, 'download.bin'))
      File.write(File.join(dir, 'private.txt'), 'outside')
      File.symlink('../private.txt', File.join(root, 'other.txt'))
      request = Rack::MockRequest.new(Egalite::Handler.new(static_root: root))
      response = request.get('/static/download.bin')
      assert_equal 200, response.status
      assert_equal bytes, response.body.b
      assert_equal '4', response['content-length']
      assert_equal 'application/octet-stream', response['content-type']
      assert_equal 403, request.get('/static/other.txt').status
      assert_equal 404, request.get('/static/absent.txt').status
    end
  end

  def test_basic_auth_validates_the_credential_format
    req = Struct.new(:authorization).new('Basic')
    assert_equal 400, Egalite::Auth::Basic.authorize(req, 'test') { flunk }.first
    ['', 'two:parts'].each do |secret|
      req.authorization = 'basic ' + ["example:#{secret}"].pack('m0')
      assert_equal true, Egalite::Auth::Basic.authorize(req, 'test') { |user, pass| user == 'example' && pass == secret }
    end
  end

  def test_file_access_log_is_written_and_closed
    Dir.mktmpdir do |dir|
      Egalite::AccessLogger.open(dir) { Egalite::AccessLogger.write('first request') }
      Egalite::AccessLogger.write('after block')
      assert_equal "first request\n", File.read(Dir[File.join(dir, '*.log')].fetch(0))
    end
  end
end
