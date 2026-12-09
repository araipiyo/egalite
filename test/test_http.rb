require 'test/unit'
require 'test/unit/rr'
require 'egalite/http'

class T_HTTP < Test::Unit::TestCase
  def test_basic_auth_encodes_long_credentials_without_line_breaks
    username = 'account' * 10
    password = 'password:part' * 10
    options = {basic_auth: [username, password]}

    Egalite::HTTP.parse_options(options)
    request = Net::HTTP::Get.new('/', options[:header])
    scheme, encoded = request['Authorization'].split(' ', 2)

    assert_equal 'Basic', scheme
    assert_equal "#{username}:#{password}", encoded.unpack1('m0')
  end

  def test_https_validates_the_server_identity
    connection, = Egalite::HTTP.parse_url('https://example.org/', {})
    assert_predicate connection, :use_ssl?
    assert_equal OpenSSL::SSL::VERIFY_PEER, connection.verify_mode
    assert_equal true, connection.verify_hostname
  end

  def test_client_headers_are_scoped_to_one_request
    response = Struct.new(:body, :code, :to_hash).new('ok', '200', {'content-length' => ['2']})
    url = 'http://example.org/path'.freeze
    input_headers = {'Accept' => 'text/plain'}.freeze
    options = {header: input_headers, basic_auth: ['test', 'local'], params: {q: 'value'}}.freeze
    client = Object.new
    stub(Egalite::HTTP).parse_url { |target, _opts| [client, URI.parse(target)] }
    headers = input_headers.merge('Authorization' => 'Basic ' + ['test:local'].pack('m0'))
    mock(client).get('/path?q=value', headers) { response }
    mock(client).post('/path', 'body', headers) { response }
    assert_equal 2, Egalite::HTTP.get(url, options)[:headers][:content_length]
    assert_equal 'ok', Egalite::HTTP.post(url, 'body', options)[:body]
    assert_equal({'Accept' => 'text/plain'}, input_headers)
  end
end
