#!/usr/bin/env ruby
# Read a Scout TSV through the native API, honoring the '#:' preamble, and
# access values through NAMED fields of the declared table type.
#
# Usage (from the Workspace checkout root):
#
#     ruby doc/user/examples/tsv/read_named_fields.rb [table.tsv]
#
# Without an argument the sibling fixture signatures.tsv is read.
#
# This example covers only named-field access. The full Scout TSV
# programming API (traverse, joins, persistence, streaming) is documented
# in scout-gear doc/user/ProcessingTabularData.md.

require 'scout'
require 'pathname'

file = ARGV[0] || File.expand_path('signatures.tsv', __dir__)
abort "usage: ruby #{$PROGRAM_NAME} [table.tsv]" unless File.file?(file)

# TSV.open reads the '#:' preamble itself: '#: :type=:list' selects the
# value shape, so no explicit type: is needed for a canonical file.
tsv = TSV.open(file)

puts "file:      #{Pathname.new(file).expand_path.relative_path_from(Pathname.pwd)}"
puts "key_field: #{tsv.key_field}"
puts "fields:    #{tsv.fields.join(', ')}"
puts "type:      :#{tsv.type}"

# With a :list table, tsv[key] returns one row whose fields can be
# addressed BY NAME (row['Size']) or by position (row[tsv.fields.index('Size')]).
tsv.keys.sort.each do |key|
  row    = tsv[key]
  size   = row['Size']
  hits   = row['Hits']
  pvalue = row['P-value']

  # Missing cells parse as "" — a recorded zero parses as "0".
  # Convert only non-missing values: '' is NOT a zero.
  missing_p = pvalue.nil? || pvalue.to_s.empty?
  puts format('  %-8s size=%-4s hits=%-3s p-value=%-6s missing_p=%s',
              key, size, hits, missing_p ? '-' : pvalue, missing_p)
end
