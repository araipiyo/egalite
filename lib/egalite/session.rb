
require 'openssl'
require 'rack/utils'

module Egalite
class Session
  attr_accessor :expire_after, :hash, :cookie_name

  def initialize(env, cookies, opts = {})
    @env = env
    @cookies = cookies
    @cookie_name = opts[:cookie_name] || 'egalite_session'
    @expire_after = opts[:expire_after] || (86400 * 30)
    @individual_expire = opts[:individual_expire]
    @secure = opts[:secure] || false
    @httponly = opts.fetch(:httponly, true)
    @path = opts[:path] || '/'
    @hash = {}
    @loaded = false
  end
  def create
    raise NotImplementedError
  end
  def load
    raise NotImplementedError
  end
  def save
    raise NotImplementedError
  end
  def delete
    raise NotImplementedError
  end
  def [](k)
    @hash[k]
  end
  def []=(k,v)
    @hash[k] = v
  end
end
class SessionSequel < Session
  def self.create_table(db, opts = {})
    table = opts[:table_name] || :sessions
    
    db.create_table(table) {
      primary_key :id, :integer, :auto_increment => true
      column :mac, :varchar
      column :updated_at, :timestamp
      column :expire_sec, :integer    # 任意項目: 個別に有効期限設定可能
    }
  end
  def expire(t = nil, values = @hash)
    t ||= Time.now
    if @individual_expire and values and values[:expire_sec]
      t + values[:expire_sec]
    else
      t + @expire_after
    end
  end

  def initialize(env, cookies, opts = {}) 
    @db = env.db
    @table = opts[:tablename] || :sessions
    
    super(env, cookies, opts)
  end
  def cookie
    {
      :value => @sstr,
      :expires => expire,
      :path => @path,
      :secure => @secure,
      :httponly => @httponly
    }
  end
  def sstr
    @sstr
  end
  def _load(_sstr)
    return false unless _sstr and _sstr.size > 0
    (sid,mac) = _sstr.split(/_/)

    sid = sid.to_i
    return false if sid <= 0
    return false unless mac and mac.size > 0

    rec = @db[@table][:id => sid]
    return false unless rec && rec[:mac] && Rack::Utils.secure_compare(rec[:mac], mac)
    
    # timeout check
    updated = rec[:updated_at]
    return false unless updated && Time.now < expire(updated, rec)
    
    @sstr = _sstr
    @hash = rec
    @sid = sid
    @mac = mac
    @loaded = true
    @cookies[@cookie_name] = cookie
    
    @db[@table].filter(:id => sid).update(:updated_at => Time.now)

    true
  end
  def load_from_param(_sstr)
    _load(_sstr)
  end
  def load
    _sstr = @cookies[@cookie_name]
    _sstr = _sstr[0] if _sstr.is_a?(Array)
    _load(_sstr)
  end
  def create(hash = nil)
    @sid = @db[@table].insert({})
    @mac = OpenSSL::Random.random_bytes(16).unpack1('H*')
    hash ||= {}
    @db[@table].filter(:id => @sid).update(hash.merge(:mac => @mac,:updated_at => Time.now))
    @hash = @db[@table][:id => @sid]

    @sstr = "#@sid" + "_#@mac"
    @cookies[@cookie_name] = cookie
    @loaded = true

    true
  end
  def delete
    @cookies[@cookie_name] = {
      :value => nil,
      :expires => Time.now - 3600,
      :path => @path,
      :secure => @secure,
      :httponly => @httponly
    }
    @db[@table].filter(:id => @sid).delete
    @sstr = @sid = @mac = nil
    @hash = {}
    @loaded = false
    true
  end
  def save
    return false unless @loaded
    [:updated_at, :mac, :id].each { |s| @hash.delete(s) }
    @db[@table].filter(:id => @sid).update(
      {:updated_at => Time.now}.merge(@hash)
    )
    true
  end
end
end # module
