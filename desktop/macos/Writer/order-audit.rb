# Compare archived Apple decisions on the same papers, in both arm orders.
# Report losses separately: a provider veto can remove a review record even
# when no answer was promoted. Never use a mirrored draft to fill that gap.
require 'json'
Dir.chdir(File.join(__dir__, 'evaluation'))
baseline, candidate = ARGV
abort 'Expected two revision tags' unless ARGV.size == 2 && ARGV.all? { |s| s.match?(/\Arevision\d+\z/) }

def read_order(prefix, tag)
  rows = JSON.parse(File.read("#{prefix}-#{tag}-apple.json"))
  inputs = JSON.parse(File.read("#{prefix}-papers.json"))
  raise 'Paper order changed' unless rows.map { |r| r.fetch('id') } == inputs.map { |p| p.fetch('id') }
  rows
end

failures = []
%w[rctart rctart-held ctro ctro-held ctro-gl].each do |set|
  direct = read_order(set, candidate)
  reverse = read_order(set + '-reversed', candidate)
  old = read_order(set, baseline)
  path = "#{set}-reversed-#{baseline}-apple.json"
  old_reverse = read_order(set + '-reversed', baseline) if File.exist?(path)
  counts = Hash.new(0)
  direct.zip(reverse,old).each_with_index do |(a,b,prior),i|
    id = a.fetch('id')
    raise 'Unexpected paper' unless [b,prior].all? { |r| r.fetch('id') == id }
    if old_reverse
      other = old_reverse.fetch(i)
      counts[:old_asymmetric] += 1 if prior.fetch('declined') != other.fetch('declined')
      counts[:reverse_review_lost] += 1 if other['statistics'] && !b['statistics']
      failures << "#{set}: unblocked reverse #{id}" if other['declined'] && !b['declined']
    end
    if a.fetch('declined') != b.fetch('declined')
      counts[:asymmetric] += 1
      failures << "#{set}: inconsistent decline #{id}"
    end
    failures << "#{set}: unblocked direct #{id}" if prior.fetch('declined') && !a['declined']
    counts[:declined] += 1 if a['declined']
    [a,b].each do |row|
      if row['declined'] && (row['statistics'] || row['comparison'] || !row['verdict'].nil?)
        failures << "#{set}: output following decline #{id}"
      end
    end
    if prior['statistics']
      counts[:prior_records] += 1
      before = prior['statistics'].values_at('endpoint','fields')
      after = a['statistics']&.values_at('endpoint','fields')
      failures << "#{set}: prior measurement changed #{id}" unless after == before
    end
  end
  puts "#{set}: #{direct.size} pairs, prior asymmetry #{old_reverse ? counts[:old_asymmetric] : 'n/a'}, new #{counts[:asymmetric]}, declined #{counts[:declined]}, prior direct records #{counts[:prior_records]}, lost reverse records #{old_reverse ? counts[:reverse_review_lost] : 'n/a'}"
end
abort failures.join("\n") unless failures.empty?
