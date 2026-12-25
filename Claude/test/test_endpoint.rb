require 'test/unit'
require 'securerandom'
require 'scout'
require 'scout/llm/utils'
require 'scout/llm/chat/process/options'
require_relative '../lib/claude/endpoint'

class TestClaudeEndpoint < Test::Unit::TestCase
  def setup
    @name = "claude-test-#{SecureRandom.hex(6)}"
    @profile = {
      'backend' => 'glm',
      'url' => 'https://example.invalid/openai/v4',
      'key' => 'fixture-token',
      'model' => 'glm-test'
    }
    @loader = lambda do |name|
      assert_equal @name, name
      @profile.dup
    end
  end

  def environment(options = {})
    Claude.endpoint_environment({endpoint: @name}.merge(options),
                                endpoint_loader: @loader)
  end

  def test_glm_same_endpoint_with_anthropic_transport
    Scout::Config.with_config do
      Scout::Config.set(:claude_url, 'https://example.invalid/anthropic/', @name)
      before = ENV.to_h
      env = environment
      assert_equal({
        'ANTHROPIC_BASE_URL' => 'https://example.invalid/anthropic/',
        'ANTHROPIC_AUTH_TOKEN' => 'fixture-token',
        'ANTHROPIC_API_KEY' => nil,
        'ANTHROPIC_MODEL' => 'glm-test',
        'ANTHROPIC_DEFAULT_OPUS_MODEL' => 'glm-test',
        'ANTHROPIC_DEFAULT_SONNET_MODEL' => 'glm-test',
        'ANTHROPIC_DEFAULT_HAIKU_MODEL' => 'glm-test'
      }, env)
      assert_equal before, ENV.to_h
    end
  end

  def test_anthropic_endpoint_uses_normal_url_key_and_model
    @profile['backend'] = 'anthropic'
    @profile['url'] = 'https://api.anthropic.com'
    env = environment
    assert_equal 'https://api.anthropic.com', env['ANTHROPIC_BASE_URL']
    assert_equal 'fixture-token', env['ANTHROPIC_API_KEY']
    assert_nil env['ANTHROPIC_AUTH_TOKEN']
    assert_equal 'glm-test', env['ANTHROPIC_MODEL']
  end

  def test_explicit_model_wins_over_claude_specific_model_and_yaml
    Scout::Config.with_config do
      Scout::Config.set(:claude_url, 'https://example.invalid/anthropic/', @name)
      Scout::Config.set(:claude_model, 'claude-transport-model', @name)
      Scout::Config.set(:claude_auth, 'api_key', @name)
      assert_equal 'claude-transport-model', environment['ANTHROPIC_MODEL']
      env = environment(model: 'selected-model')
      assert_equal 'selected-model', env['ANTHROPIC_MODEL']
      %w[OPUS SONNET HAIKU].each do |tier|
        assert_equal 'selected-model', env["ANTHROPIC_DEFAULT_#{tier}_MODEL"]
      end
      assert_equal 'fixture-token', env['ANTHROPIC_API_KEY']
      assert_nil env['ANTHROPIC_AUTH_TOKEN']
    end
  end

  def test_chat_sticky_options_are_consumed
    Scout::Config.with_config do
      Scout::Config.set(:claude_url, 'https://example.invalid/anthropic/', @name)
      chat = [
        {role: :user, content: 'Hello'},
        {role: :sticky_option, content: "endpoint #{@name}"},
        {role: :sticky_option, content: 'model selected-model'}
      ]
      # AgentWorkflow#options -> LLM.options -> Chat.options.
      env = Claude.endpoint_environment(Chat.options(chat), endpoint_loader: @loader)
      assert_equal 'selected-model', env['ANTHROPIC_MODEL']
      assert_equal ['user'], chat.map { |m| m[:role].to_s }
    end
  end

  def test_default_endpoint_from_scout_config
    Scout::Config.with_config do
      Scout::Config.set(:endpoint, @name, :Claude)
      Scout::Config.set(:claude_url, 'https://example.invalid/anthropic/', @name)
      env = Claude.endpoint_environment({}, endpoint_loader: @loader)
      assert_equal 'glm-test', env['ANTHROPIC_MODEL']
    end
  end

  def test_key_uses_existing_scout_url_scoped_config
    @profile.delete('key')
    @profile['backend'] = 'claude-test-provider'
    Scout::Config.with_config do
      Scout::Config.set(:claude_url, 'https://other.invalid/anthropic/', @name)
      Scout::Config.set(:key, 'scout-url-key', 'claude-test-provider_ask.example.invalid')
      env = environment
      assert_equal 'scout-url-key', env['ANTHROPIC_AUTH_TOKEN']
    end
  end

  def test_missing_model_fails_before_invoking_cli
    @profile.delete('model')
    @profile['backend'] = 'claude-test-provider'
    Scout::Config.with_config do
      Scout::Config.set(:claude_url, 'https://example.invalid/anthropic/', @name)
      # No model in the endpoint YAML and an empty transport-specific model.
      Scout::Config.set(:claude_model, '', @name)
      assert_raise(ParameterException) { environment }
    end
  end

  def test_non_anthropic_endpoint_requires_the_compatible_url
    assert_raise(ParameterException) { environment }
  end

  def test_unknown_endpoint_does_not_fall_back_to_inherited_credentials
    assert_raise(RuntimeError) { Claude.endpoint_environment({endpoint: @name}) }
  end

  def test_no_endpoint_preserves_environment_mode
    assert_equal({}, Claude.endpoint_environment({endpoint: ''},
                                                 endpoint_loader: @loader))
  end

  def test_unauthenticated_endpoint_clears_both_credentials
    Scout::Config.with_config do
      Scout::Config.set(:claude_url, 'http://localhost:9000', @name)
      Scout::Config.set(:claude_auth, 'none', @name)
      env = environment
      assert_nil env['ANTHROPIC_API_KEY']
      assert_nil env['ANTHROPIC_AUTH_TOKEN']
    end
  end
end
