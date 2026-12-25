require 'uri'

module Claude
  # The endpoint is a normal Scout endpoint, not a second registry of
  # credentials/models. Only the transport may need to differ: Claude Code
  # always speaks Anthropic Messages, even if Scout uses Chat Completions.
  def self.load_endpoint(endpoint)
    path = Scout.etc.AI[endpoint]
    raise "Endpoint not found #{endpoint}" unless path.find_with_extension(:yaml).exists?

    path.yaml
  end

  def self.endpoint_environment(options, endpoint_loader: method(:load_endpoint))
    options = IndiferentHash.setup(options.dup)
    endpoint = options[:endpoint]
    endpoint ||= Scout::Config.get(:endpoint, :Claude, :ask, :llm,
                                   env: 'ASK_ENDPOINT,LLM_ENDPOINT,ENDPOINT,LLM,ASK')

    # Preserve the old environment/login-based Claude invocation when no
    # Scout endpoint has been selected.
    return {} if endpoint.nil? || endpoint == false || endpoint.to_s.empty?
    endpoint = endpoint.to_s

    explicit_model = options[:model]
    options = IndiferentHash.add_defaults(options, endpoint_loader.call(endpoint))
    tag = (options[:backend] || Scout::Config.get(:backend, :ask, :llm,
              env: 'ASK_BACKEND,LLM_BACKEND', default: :responses)).to_s

    scout_url = options[:url] || Scout::Config.get(:url, "#{tag}_ask", :ask, tag,
                                                    env: "#{tag.upcase}_URL")

    # A config entry scoped to this endpoint lets the same YAML work for
    # both Scout's native protocol and Claude's Anthropic-compatible one.
    # Do not place Claude-only keys in the shared endpoint YAML: Scout
    # merges those keys directly into its own inference options.
    url = Scout::Config.get(:claude_url, endpoint)
    url ||= scout_url || 'https://api.anthropic.com' if tag == 'anthropic'
    if url.to_s.empty?
      raise ParameterException, "Claude endpoint #{endpoint}: set claude_url in Scout config for the Anthropic-compatible base URL"
    end

    begin
      uri = URI.parse(url.to_s)
      unless %w[http https].include?(uri.scheme) && uri.host && uri.userinfo.nil?
        raise URI::InvalidURIError
      end
    rescue URI::InvalidURIError
      raise ParameterException, "Claude endpoint #{endpoint}: invalid Anthropic-compatible base URL"
    end

    # Use the normal Scout URL when locating its existing key/model (keys
    # may be scoped by URL in Scout config), rather than the alternative
    # protocol's URL.
    model = explicit_model || Scout::Config.get(:claude_model, endpoint) ||
            options[:model] || LLM.get_url_config(:model, scout_url || url,
              :openai_ask, :ask, :openai, env: "#{tag.upcase}_MODEL,MODEL")
    if model.to_s.empty?
      raise ParameterException, "Claude endpoint #{endpoint}: no model configured"
    end

    native = uri.scheme == 'https' && uri.host == 'api.anthropic.com'
    auth = Scout::Config.get(:claude_auth, endpoint,
                             default: native ? 'api_key' : 'auth_token').to_s
    unless %w[api_key auth_token none].include?(auth)
      raise ParameterException, "Claude endpoint #{endpoint}: claude_auth must be api_key, auth_token or none"
    end

    key = nil
    unless auth == 'none'
      key = options[:key] || LLM.get_url_config(:key, scout_url || url,
                "#{tag}_ask", :ask, tag, env: "#{tag.upcase}_KEY")
      if key.to_s.empty?
        raise ParameterException, "Claude endpoint #{endpoint}: no key configured (use claude_auth none for an intentionally unauthenticated endpoint)"
      end
    end

    # Explicit nil removes stale credentials inherited from a previously
    # sourced backend script. This hash is passed directly to spawn through
    # CMD.cmd(env: ...), never exported from Scout or put in the CLI argv.
    env = {
      'ANTHROPIC_BASE_URL' => url.to_s,
      'ANTHROPIC_AUTH_TOKEN' => auth == 'auth_token' ? key.to_s : nil,
      'ANTHROPIC_API_KEY' => auth == 'api_key' ? key.to_s : nil,
      'ANTHROPIC_MODEL' => model.to_s
    }
    %w[OPUS SONNET HAIKU].each do |tier|
      env["ANTHROPIC_DEFAULT_#{tier}_MODEL"] = model.to_s
    end
    env
  end
end
