require 'rubygems'
require 'sequel'
require 'egalite'
require 'rackup'
require 'openssl'

db = Sequel.connect(ENV.fetch('DATABASE_URL', 'postgres://test:test@localhost/egalite'))
db.create_table?(:sessions) do
  primary_key :id
  String :mac
  DateTime :updated_at
  Integer :user_id
end
db.create_table?(:users) do
  primary_key :id
  String :name
  String :email, unique: true
  String :hashed_password
end

class User < Sequel::Model(db[:users])
  def self.derive_password(password, salt)
    OpenSSL::PKCS5.pbkdf2_hmac(password, salt, 600_000, 32, 'SHA256').unpack1('H*')
  end

  def password=(password)
    return if password.to_s.empty?
    salt = OpenSSL::Random.random_bytes(16).unpack1('H*')
    self.hashed_password = ['pbkdf2-sha256', salt, User.derive_password(password, salt)].join('$')
  end

  def password
    ''
  end

  def self.lookup(email, password)
    return unless email.is_a?(String) && password.is_a?(String) && !password.empty?
    where(email: email).order(:id).each do |user|
      return user if user.authenticate_password(password)
    end
    nil
  end

  def authenticate_password(password)
    return false unless hashed_password
    if hashed_password.match?(/\A[0-9a-f]{32}\z/)
      legacy = OpenSSL::Digest::MD5.hexdigest("#{password}piyopiyo")
      return false unless OpenSSL.fixed_length_secure_compare(legacy, hashed_password)
      self.password = password
      return self.class.where(id: id, hashed_password: legacy).update(hashed_password: hashed_password) == 1
    end

    scheme, salt, digest = hashed_password.split('$', 3)
    return false unless scheme == 'pbkdf2-sha256' && digest&.match?(/\A[0-9a-f]{64}\z/)
    OpenSSL.fixed_length_secure_compare(self.class.derive_password(password, salt), digest)
  end

  def save_profile
    db.transaction(mode: :immediate) do
      if new? || modified?(:email)
        # Older tables can already contain duplicates and lack a unique constraint.
        self.class.dataset.lock('SHARE ROW EXCLUSIVE') if db.database_type == :postgres
        next false if self.class.where(email: email).exclude(id: id).any?
      end
      save_changes
      true
    end
  rescue Sequel::UniqueConstraintViolation
    false
  end
end

class DefaultController < Egalite::Controller
  def before_filter
    if %w[login logout edit_post destroy].include?(req.action_method)
      request = req.rack_request
      return false unless request.post? && request.get_header('HTTP_ORIGIN') == request.base_url
    end
    true
  end

  def get
    [
     link_to('list', :action => :list),
    ].flatten.join('<br/>')
  end
  def list
    current_user = User[session[:user_id]] if session[:user_id]
    [
     "Welcome #{current_user ? escape_html(current_user.name) : 'guest'}",
     session[:user_id] ? "<form action='logout' method='post'><button>logout</button></form>" : '',
     
     "<form action='login' method='post'>",
     "Email: <input type='text' name='email'/>",
     "Password: <input type='password' name='password'/>",
     "<input type='submit' value='login'/>",
     "</form>",
     link_to('new user', :action => :edit),
     "** username / email **",
     User.map { |user|
       if session[:user_id] == user.id
         "#{link_to(user.name, :action => :edit, :id => user.id)} / #{escape_html(user.email)} " \
           "<form action='destroy/#{user.id}' method='post'><button>destroy</button></form>"
       else
         "#{escape_html(user.name)} / #{escape_html(user.email)}"
       end
     }
    ].flatten.join('<br/>')
  end
  def login
    user = User.lookup(params[:email],params[:password])
    return "email and/or password is not correct." unless user
    
    session.create(:user_id => user.id)
    redirect :action => :list
  end
  def logout
    session.delete
    redirect :action => :list
  end
  def edit_get(id)
    return notfound if id && id != session[:user_id].to_s
    id ? (User[id] || notfound) : {}
  end
  def edit_post(id)
    return notfound if id && id != session[:user_id].to_s
    user = id ? User[id] : User.new
    return notfound unless user
    return 'Password required' if user.new? && params[:password].to_s.empty?
    user.name = params[:name]
    user.email = params[:email]
    user.password = params[:password]
    return [409, {'content-type' => 'text/plain'}, ['Email already in use']] unless user.save_profile
    redirect :action => :list
  end
  def destroy(id)
    return notfound unless id && id == session[:user_id].to_s
    user = User[id]
    return notfound unless user
    user.destroy
    session.delete
    redirect :action => :list
  end

end

ShowException = ENV['EGALITE_SHOW_EXCEPTION'] == '1'
RouteDebug = false

begin
  egalite = Egalite::Handler.new(
    :db => db,
    :template_path => File.join(__dir__, 'pages'),
    :session_handler => Egalite::SessionSequel
  )
  Rackup::Handler::WEBrick.run(egalite, Port: 4000)
ensure
  db.disconnect
end

