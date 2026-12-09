require 'test/unit'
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
end
