
module Egalite
  module Auth
    class Basic
      def self.authorize(req,realm)
        auth = req.authorization
        return unauthorized(realm) if auth.blank?
        (method,credentials) = auth.split(' ', 2)
        return bad_request unless method&.casecmp?("basic") && credentials
        begin
          decoded = credentials.unpack1("m0")
        rescue ArgumentError
          return bad_request
        end
        username, separator, password = decoded.partition(':')
        return bad_request if separator.empty?
        return unauthorized(realm) unless yield(username,password)
        true
      end
      def self.unauthorized(realm)
        return [ 401,
          { 'Content-Type' => 'text/plain',
            'Content-Length' => '0',
            'WWW-Authenticate' => 'Basic realm="%s"' % realm },
          []
        ]
      end
      def self.bad_request
        return [ 400,
          { 'Content-Type' => 'text/plain',
            'Content-Length' => '0' },
          []
        ]
      end
    end
  end
end

