require 'shellwords'

module FitAgent
  # Root-level evaluator files are never execution inputs. Keep rubrics next
  # to the use-case directory, not inside it.
  EVALUATOR_FILES = %w[analyze.chat analysis.chat].freeze

  def self.check_scenario_directory(directory)
    raise ParameterException, "Expected a use-case directory, not a job result: #{directory}" unless File.directory?(directory)
    misplaced = EVALUATOR_FILES.select do |name|
      path = File.join(directory.to_s, name)
      File.exist?(path) || File.symlink?(path)
    end
    unless misplaced.empty?
      raise ParameterException, "Move #{misplaced.join(', ')} outside the use-case directory and pass --evaluation to analyze/bundle. Evaluator material must not affect execution identity."
    end
  end
  input :agents, :path, 'Path to agent definitions'
  input :use_case, :path, 'Path to use case dir', nil, required: true
  input :endpoint, :select, 'Endpoint for the working agent', nil, hidden: true
  input :main_agent, :string, 'Main agent to run', 'MainAgent'
  input :repo, :path, 'Optional target repository to stage inside the sandbox (copied or linked per repo_mode)', nil
  input :repo_mode, :select, 'How to stage :repo (copy = isolated snapshot, link = shared, live, git = clone if repo or copy)', 'copy', hidden: 'true'
  input :exclude, :array, 'Path patterns to exclude when staging :repo in copy mode', ['var', '.git', 'tmp']
  task :use_case => :text do |agents,use_case,endpoint,main_agent,repo,repo_mode,exclude|

    agents = Path.setup(agents.to_s).find if agents

    use_case = Path.setup(use_case.to_s).find
    FitAgent.check_scenario_directory(use_case)

    Open.mkdir files_dir
    # Stage the target repository, if any, so the agent actually works on the
    # code under test instead of an empty sandbox (supports "any repository").
    if repo && Open.exists?(repo)
      repo = Path.setup(repo.to_s)
      repo_name = File.basename(repo.to_s.sub(/\/*$/,''))
      target = file(repo_name)

      case repo_mode.to_s
      when 'link'
        FitAgent.check_scenario_directory(repo)
        Open.ln_s(repo.realpath, target) unless Open.exists?(target)
      else
        if Open.directory?(repo['.git']) && repo_mode == 'git'
          CMD.cmd("git clone -q --no-hardlinks '#{repo}' #{target}")
        else
          CMD.cmd_log("rsync -a --exclude main.chat.files --exclude .git --exclude tmp --exclude etc/AI --exclude /analyze.chat --exclude /analysis.chat #{Shellwords.escape(repo.to_s + '/')} #{Shellwords.escape(target.to_s + '/')}")
        end unless Open.exists?(target)
        # Never let endpoint credentials travel with a staged repository copy.
        Open.rm_rf target['etc/AI'].find if Open.exists?(target['etc/AI'].find)
      end

      sandbox = target
    else
      sandbox = file('sandbox')
    end

    # Old partial job directories may predate the evaluator separation.
    FitAgent::EVALUATOR_FILES.each { |name| FileUtils.rm_rf(File.join(sandbox.to_s, name)) } unless repo && repo_mode.to_s == 'link'
    set_info :sandbox, sandbox

    log :copy_use_case, 'Preparing use case'
    use_case.glob('*').each do |file|
      raise "Should not copy files in 'link' mode" if repo && repo_mode.to_s == 'link'
      Open.cp file, sandbox[File.basename(file)]
    end

    Open.mkdir sandbox.lib unless Open.exists?(sandbox.lib)
    # Local var/cache inside sandbox: with ~/.scout read-only today, Scout.var
    # would otherwise resolve the ask-cache to ~/.scout/var/cache (EROFS).
    # A sandbox-local var dir wins the resolution order and keeps writes inside the job.
    Open.mkdir sandbox.var.cache.ask

    # Copy endpoint definitions (etc/AI) into the sandbox so the inner agent
    # resolves -e <endpoint> from its own cwd instead of a global ~/.scout.
    # Hygiene: the openwebui backend does NOT resolve env: placeholders, so a
    # literal env: value would 401. Instead the sandbox file materializes the
    # key from SCOUT_AI_<NAME>_KEY when present; the file then contains the
    # key, but it lives only in the per-run job sandbox, is never committed,
    # and git-ignored patterns cover it. When the env var is absent we copy
    # the repo etc/AI verbatim and warn (keeps offline/other setups working).
    endpoint_etc = Path.setup('etc/AI')
    if endpoint_etc.exists?
      log :copy_endpoints, 'Preparing endpoints'
      Open.mkdir sandbox.etc.AI.find
      Dir.glob(File.join(endpoint_etc.find, '*')).sort.each do |ep_file|
        ep_name = File.basename(ep_file.to_s)
        body = Open.read(ep_file.to_s)
        env_key = ENV["SCOUT_AI_#{ep_name.upcase}_KEY"]
        if env_key
          body = body.gsub(/^(key\s*:\s*)\S.*$/) { "#{$1}#{env_key}" }
          Log.info "FitAgent: sandbox key for endpoint #{ep_name} injected from env SCOUT_AI_#{ep_name.upcase}_KEY"
        else
          Log.high "FitAgent: SCOUT_AI_#{ep_name.upcase}_KEY not set; copying etc/AI/#{ep_name} verbatim into the run sandbox"
        end
        Open.write(sandbox.etc.AI[ep_name].find, body)
      end
    end

    # Write jobs, caches, etc under the current directory
    path_maps = sandbox['etc/path_maps']
    unless path_maps.exists?
      Open.write path_maps, <<-EOF
default: :current
      EOF
    end

    # Add agent directory
    log :copy_agents, 'Preparing agents'
    Open.cp agents, sandbox.Agent if agents

    # Link the workflows referenced by the agent suite (introduce:/tool:
    # entries) into the sandbox, so the inner agent resolves them locally
    # instead of attempting a GitHub clone that fails offline/behind proxies.
    # FitAgent always ships MiniTools into the sandbox: the agent under test
    # gets a working set of execution primitives (sh, read, write, list) no
    # matter which checkout the run was started from. Heavyweight tool
    # workflows (the configured target workflow etc.) are often unavailable
    # from inside the sandbox (checkout layout, missing repo, offline
    # autoinstall).
    
    introduced = []

    # Discover actual staged agent definitions, including scenario-local ones.
    staged_agents = sandbox.Agent

    chat_files = []
    chat_files << sandbox['main.chat'] if sandbox['main.chat'].exists?
    chat_files += staged_agents.glob("**/start_chat") if staged_agents.exists?
    chat_files.each do |f|
      next unless File.file?(f.to_s)
      Open.read(f).scan(/^\s*(?:introduce|tool):\s*(\S+)/).each do |m|
        introduced << m.first unless introduced.include?(m.first)
      end
    end

    wf_search = [File.join(FITAGENT_ROOT, 'workflows'), File.dirname(FITAGENT_ROOT),
                 'workflows', Workflow.workflow_dir.to_s].compact.map(&:to_s).uniq

    log :copy_workflows, 'Preparing workflows'
    sandbox_workflows = sandbox.workflows
    Open.mkdir sandbox_workflows unless Open.exists?(sandbox_workflows)
    introduced.each do |name|
      next if name == 'none' || Open.exists?(sandbox_workflows[name])
      found = wf_search.map { |p| File.join(p.to_s, name) }.find { |p| Open.directory?(p) }
      FileUtils.ln_s(File.realpath(found), sandbox_workflows[name]) if found
    end

    severity = config :severity, :log, :log_ask, default: Log.severity
   # Run
    log :ask, "Asking #{main_agent}"
    Misc.in_dir sandbox do 
      Misc.with_env_hash({
        'SCOUT_NO_ASK_CACHE' => 'recursive',
        'ASK_PERSIST' => 'false',
        'SCOUT_WORKFLOW_AUTOINSTALL' => 'false',

        # ~/.scout is read-only in this session; inner agent process gets a
        # writable HOME with etc/software symlinked to the real one.
        #'SCOUT_WORKFLOW_DIR' => '/tmp/scouthome/.scout/workflows',
        #'HOME' => '/tmp/scouthome',
        # We are already inside an outer bwrap sandbox here; nested user
        # namespaces are denied by the kernel, so the agent's exec tools must
        # not try to create their own bwrap (documented escape hatch).
        # The config continue prevents erasing the job.
        'BWRAP_PATH' => 'false',
      }) do
        begin
          logfile = file('log.txt')
          #io =CMD.cmd('scout-ai', "agent ask #{main_agent} -c main.chat -e #{endpoint} --log #{severity} -ck 'directory #{Scout.var.jobs.find(:current)} workflow_jobs,path /usr/bin/bwrap bwrap,continue true error' > #{self.tmp_path} 2> #{logfile}", pipe: true)
          io =CMD.cmd('scout-ai', "agent ask #{main_agent} -c main.chat -e #{endpoint} --log #{severity} -ck 'path /usr/bin/bwrap bwrap,continue true error' > #{self.tmp_path} 2> #{logfile}", pipe: true)

          tail = CMD.cmd("tail -f '#{logfile}'", pipe: true)
          Open.consume_stream(tail, true, STDERR, false)
        ensure
          io.join
        end
        nil
      end
    end
    nil
  end


  dep :use_case
  input :instructions, :text, "Explicit instructions for the ChatAnalyst; override evaluation file"
  input :evaluation, :file, "Evaluator chat outside the use-case directory", nil
  input :experiment, :string, "Experiment tag recorded in the report header for cross-repo bookkeeping", "Default"
  input :endpoint_analyst, :select, 'Endpoint used only by ChatAnalyst', :default, hidden: true
  extension :md
  task :analyze => :text do |instructions,evaluation,experiment,endpoint_analyst|
    use_case = dependencies.first
    sandbox = Path.setup(use_case.info[:sandbox] || use_case.file('sandbox'))
    main_chat = sandbox['main.chat']

    analyst = LLM.load_agent :ChatAnalyst, endpoint: endpoint_analyst
    analyst.save_file = file('analysis.chat')
    Chat.allow_job use_case

    analyst.start

    if instructions && ! instructions.strip.empty?
      analyst.user instructions
    elsif evaluation
      analyst.follow LLM.chat(evaluation)
    else
      analyst.user <<-EOF
Analyse the chat to evaluate following this criteria:

- was it sucessfull
- was tool calling used, and used appropriatedly
- was the token usage reasonable, consider also cached tokens when appropriate
- if there were complex multi-agent patterns, did they succeed

Follow any job and agent dependencies that you find to explore the entire chat provenance
      EOF
    end

    analyst.user <<-EOF
Below is the Use Case report
    EOF

    analyst.file use_case.path

    analyst.user <<-EOF
The Use Case was run here: #{sandbox}, and chat file is here: #{main_chat}.
Treat the completed execution as evidence: do not modify it. Return your assessment as the analysis job result.
    EOF

    Misc.in_dir sandbox do
      analyst.chat
    end
  end

  export :use_case, :analyze

  input :skip_analysis, :boolean, 'Do not run the analysis step, just bundle the use_case'
  dep :use_case
  dep :analyze do |jobname,options,dependencies|
    unless options[:skip_analysis]
      # Evaluate exactly the run this bundle exports, including when the
      # caller supplied an existing Step with a native dependency override.
      if options.key?('FitAgent#use_case') || options.key?(:'FitAgent#use_case')
        options.merge('FitAgent#use_case' => dependencies.first)
      else
        options
      end
    end
  end
  task :bundle => :array do |skip_analysis|
    use_case = step(:use_case)

    file('use_case.md').write use_case.load
    file('log.txt').write use_case.file('log.txt').read

    unless skip_analysis
      analyze = step(:analyze)
      unless analyze.step(:use_case).path.to_s == use_case.path.to_s
        raise ParameterException, 'Analysis and bundle refer to different executions'
      end
      file('analyze.md').write analyze.load
      transcript = analyze.file('analysis.chat')
      Open.cp transcript, file('analysis.chat') if Open.exists?(transcript)
    end

    sandbox = Path.setup(use_case.info[:sandbox])
    target = file('files')
    Open.mkdir target

    # Do not export materialized endpoint keys from any etc/AI directory.
    # This is a review bundle, not a complete or secret-scanned state snapshot.
    CMD.cmd("cd #{Shellwords.escape(sandbox.to_s)} && find . -path '*/etc/AI' -prune -o -type f -newer #{Shellwords.escape(use_case.files_dir.to_s)} -print0 | rsync -av --files-from=- --from0 ./ #{Shellwords.escape(target.to_s)}")

    files
  end
end
