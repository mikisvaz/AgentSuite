#!/usr/bin/env ruby
# Population check on a keyed table that carries a grouping/total row.
#
# signatures.tsv has a 'both' row that already totals the 'positive' and
# 'negative' constituent rows (Size 200 = 120 + 80, Hits 27 = 18 + 9).
# Selecting one population therefore means reading ONE row and CHECKING
# the denominator — not summing rows, which would count every constituent
# twice once the total row is included.
#
# Usage (from the Workspace checkout root):
#
#     ruby doc/user/examples/tsv/population_check.rb [table.tsv]
#
# This is a programming check on key selection. It does not change, or
# rely on, any generic parser inferring aggregate-row semantics: the
# grouping relationship is stated in the table (the 'Note' field) and
# verified here explicitly.

require 'scout'

file = ARGV[0] || File.expand_path('signatures.tsv', __dir__)
abort "usage: ruby #{$PROGRAM_NAME} [table.tsv]" unless File.file?(file)

TOTAL       = 'both'
CONSTITUENTS = %w[positive negative]

tsv = TSV.open(file)

row = tsv[TOTAL]
abort "no '#{TOTAL}' row in #{file}" if row.nil?
note = row['Note'].to_s
unless note =~ /aggregate/i
  abort "the '#{TOTAL}' row does not declare itself a grouping row (Note: #{note.inspect})"
end

# Check the denominator: each total field must equal the sum over its
# constituent rows, and the constituents must not overlap the total.
%w[Size Hits].each do |field|
  expected = CONSTITUENTS.sum { |key| tsv[key][field].to_i }
  actual   = row[field].to_i
  detail   = CONSTITUENTS.map { |key| "#{key}.#{field}=#{tsv[key][field]}" }.join(' + ')
  status   = actual == expected ? 'OK' : 'MISMATCH'
  puts format('%-8s %-5s %s.%s=%d == %s', status, field, TOTAL, field, actual, detail)
  abort "denominator check failed for #{TOTAL}.#{field}" unless actual == expected
end

# Contrast: summing ALL rows double-counts the population, because the
# 'both' row restates its constituents. (The 'empty' row contributes 0.)
all_rows_size = tsv.keys.sum { |key| tsv[key]['Size'].to_i }
puts format('wrong way: sum of Size over ALL %d rows = %d (double-counts the %s population)',
            tsv.keys.length, all_rows_size, TOTAL)
puts "population check passed: select '#{TOTAL}' (Size=#{row['Size']}, Hits=#{row['Hits']}), do not sum overlapping rows"
