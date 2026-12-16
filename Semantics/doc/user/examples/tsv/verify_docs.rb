#!/usr/bin/env ruby
# Verification helper (not part of the documented examples): runs the three
# documented commands, extracts the fenced outputs advertised in
# doc/user/TSVFormat.md after each command, and diffs them.

root = File.expand_path('../../../..', __dir__)
commands = {
  'ruby doc/user/examples/tsv/read_named_fields.rb'     => 'ruby_read',
  'ruby doc/user/examples/tsv/population_check.rb'      => 'ruby_pop',
  'python3 doc/user/examples/tsv/read_scalar_tsv.py'    => 'py_read',
}

doc = File.read(File.join(root, 'doc/user/TSVFormat.md'))

def fenced_after(doc, command)
  idx = doc.index(command)
  abort "command not found in doc: #{command}" unless idx
  rest = doc[(idx + command.length)..]
  # Skip the closing fence of the command block, then open the output fence.
  close = rest.index("```\n") or abort "command block not closed: #{command}"
  rest = rest[(close + 4)..]
  start = rest.index("```\n") or abort "no output fence after #{command}"
  body = rest[(start + 4)..]
  fin = body.index("\n```") or abort "unterminated fence after #{command}"
  body[0..fin]
end

status = 0
commands.each do |command, tag|
  expected = fenced_after(doc, command)
  actual = Dir.chdir(root) do
    out = `#{command} 2>&1`
    "exit #{$?.exitstatus}\n#{out}"
  end.split("\n")[1..].join("\n") + "\n"
  exit_line = Dir.chdir(root) { `#{command} >/dev/null 2>&1`; $?.exitstatus }
  ok = actual == expected
  puts format('%-8s %-52s %s', tag, command, ok ? 'MATCH' : 'DIFF')
  unless ok
    status = 1
    File.write("/tmp/#{tag}.expected", expected)
    File.write("/tmp/#{tag}.actual", actual)
    puts "  expected -> /tmp/#{tag}.expected"
    puts "  actual   -> /tmp/#{tag}.actual"
    puts `diff /tmp/#{tag}.expected /tmp/#{tag}.actual | head -20`
    puts "  (exit status of command: #{exit_line})"
  end
end
exit status
