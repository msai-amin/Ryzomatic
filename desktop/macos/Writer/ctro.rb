# Offline evaluation only. ag-sc/CT-Corpus b1d9fcfc86ca028b6b0d6637619b07c3b1789d09
# Data/AnnotatedCorpus.zip. Exclude overlapping RCT-ART glaucoma articles.
# Never send the annotation graph to a provider.
require 'json'
require 'digest'
Dir.chdir(File.join(__dir__, 'evaluation'))
ZIP = 'ct-corpus37.zip'
abort 'Unexpected dataset' unless Digest::SHA256.file(ZIP).hexdigest == '5ba34f5cfc27e34a778a7734eda7897e8f8ba2dbe1a29cc4b646f5b6f22086eb'
def source(path)
  data = IO.popen(['unzip', '-p', ZIP, 'AnnotatedCorpus/' + path], &:read)
  raise 'Missing archive entry' unless $?.success?
  data
end

def norm(text)
  text.downcase.gsub(/[^\p{L}\p{N}]/, '')
end

def clean(text)
  text.gsub(/(?<=\d) \. (?=\d)/, '.').gsub(/([-+−]) (?=\d)/, '\1').strip
end

prefix = ENV.fetch('PAPER_SET','ctro')
abort 'Unknown set' unless %w[ctro ctro-reversed ctro-held ctro-held-reversed ctro-gl ctro-gl-reversed].include?(prefix)
glaucoma = prefix.start_with?('ctro-gl')
domain = glaucoma ? 'gl' : 'dm2'
ids = {}
previous = Dir.glob('*papers.json').sort.reject { |f| f.start_with?(glaucoma ? 'ctro-gl-' : 'ctro-') }.flat_map do |f|
  JSON.parse(File.read(f)).map do |p|
    ids[p.fetch('id').to_s] = true
    norm(p.fetch('paragraphs').join(' '))
  end
end.join("\n")
pool = {}
files = IO.popen(['unzip', '-Z1', ZIP], &:read).scan(%r{Slot-annotated/(#{domain}_(\d+)_curated)\.n-triples}).sort
raise unless files.size == (glaucoma ? 107 : 104)
files.each do |base, id|
  # Exclude schema inspection examples as well as prior test articles.
  next if ids[id] || %w[18158076 17404349 20019759].include?(id)
  graph = Hash.new { |h,k| h[k] = [] }
  source("Slot-annotated/#{base}.n-triples").scan(%r{<http://ctro/data#(\w+)> <http://ctro/data#has(\w+)> <http://ctro/data#(\w+)>}) do |a,k,b|
    graph[[a,k]] << b
  end
  mentions = Hash.new { |h,k| h[k] = [] }
  source("Entity-annotated/#{base}.annodb").each_line do |line|
    m = line.match(/\A\d+, \w+, (\d+), (\d+), "(.*?)", "", "(.*)"/)
    next unless m
    m[4].scan(%r{<http://ctro/data#(\w+)> <http://ctro/data#has(\w+)>}) do |a,k|
      mentions[[a,k]] << [m[1].to_i, m[2].to_i, clean(m[3])]
    end
  end
  sentences = {}
  tokens = {}
  source("Tokens/#{domain}_#{id}_export.csv").each_line do |line|
    m = line.match(/\A\d+, (\d+), (?:\d+, ){4}(\d+), (\d+), "(.*)"/)
    next unless m
    tokens[m[2].to_i] = [m[3].to_i,m[4]]
    sentence = sentences[m[1]] ||= [m[2].to_i, nil, []]
    sentence[1] = m[3].to_i
    sentence[2] << m[4]
  end
  # Only a single drug identity per arm. No matching based on result order.
  arms = graph.keys.select { |_,k| k == 'Arm' }.flat_map { |key| graph[key] }.uniq
  next unless arms.size == 2
  drugs = arms.map do |arm|
    meds = graph[[arm,'Intervention']].flat_map { |i| graph[[i,'Medication']] }
    next unless meds.flat_map { |m| graph[[m,'Drug']] }.uniq.size == 1
    meds.flat_map { |m| mentions[[m,'Drug']].map(&:last) }.uniq
  end
  next unless drugs.all? { |names| names && !names.empty? }
  outcomes = arms.map { |a| graph[[a,'Outcome']] + graph[[a,'AdverseEffect']] }
  choices = []
  outcomes[0].product(outcomes[1]).each do |a,b|
    ep = graph[[a,'Endpoint']]
    next unless ep.size == 1 && ep == graph[[b,'Endpoint']]
    endpoints = mentions[[ep.first, 'EndoPointDescription']].map(&:last).uniq
    next if endpoints.empty?
    %w[ResultMeasuredValue ChangeValue RelativeChangeValue PercentageAffected NumberAffected].each do |kind|
      spans = [mentions[[a,kind]], mentions[[b,kind]]]
      next unless spans.all? { |s| s.size == 1 }
      values = spans.map { |s| s.first.last }
      next unless values.uniq.size == 2 && values.all? { |v| v.match?(/\A[+\-−]?\d+(?:\.\d+)?\z/) }
      match = sentences.values.find { |lo,hi,_| spans.all? { |s| s.first[0] >= lo && s.first[1] <= hi } }
      next unless match
      sentence = clean(match.last.join(' '))
      key = norm(sentence)
      next if key.size < 60 || previous.include?(key[0,60]) || previous.include?(key[-60,60])
      names = (drugs + [endpoints]).map do |aliases|
        aliases.max_by { |s| [sentence.downcase.include?(s.downcase) ? 1 : 0, s.length] }
      end
      next unless names.map { |n| norm(n) }.uniq.size == 3 && values.all? { |v| sentence.include?(v) }
      labels = names.first(2)
      endpoint = names.last
      pairs = labels.zip(values)
      # Some curated value spans start at the first digit, not at the
      # preceding sign. Audit it separately using the original offsets.
      signed_pairs = pairs.each_with_index.map do |(name,value),index|
        start = spans[index].first.first
        prior = tokens.find { |_,(stop,_)| stop == start - 1 }
        sign = prior && prior.last.last
        sign = '' unless kind.include?('Change') && %w[+ - −].include?(sign) && value.match?(/\A\d/)
        [name,sign + value]
      end
      pairs.reverse! if Digest::SHA256.hexdigest("order:#{id}").hex.odd?
      question = "Did #{pairs[0][0]} affect #{endpoint} compared with #{pairs[1][0]}?"
      hits = names.count { |n| sentence.downcase.include?(n.downcase) }
      choices << [hits, {id:id, paragraphs:[sentence], question:question}, {endpoint:endpoint, kind:kind, pairs:pairs}, signed_pairs]
    end
  end
  pool[id] = choices.max_by { |hits,p,_| [hits, Digest::SHA256.hexdigest(p[:paragraphs].first)] } unless choices.empty?
end
held = prefix.start_with?('ctro-held')
ordered = pool.values.select { |hits,_,_| hits == 3 }.sort_by { |_,p,_| Digest::SHA256.hexdigest("article:#{p[:id]}") }
samples = held ? ordered.drop(36) : ordered.first(36)
if glaucoma
  raw = 'rctart-glaucoma.jsonl'
  abort 'Changed RCT-ART exclusion list' unless Digest::SHA256.file(raw).hexdigest == 'd90bcce606afbfff74762cedcf7b3f0084a7c27fe7c285e1acf9c8fad99157d4'
  previous_results = File.foreach(raw).map { |line| norm(JSON.parse(line)['text']) }.select { |s| s.size >= 60 }
  samples = ordered.reject do |_,p,_|
    abstract = norm(source("Tokens/gl_#{p[:id]}_export.csv").lines.map { |line| line[/, "(.*)"/,1] }.join)
    previous_results.any? { |s| abstract.include?(s[0,60]) || abstract.include?(s[-60,60]) }
  end
end
source_points = samples.map(&:last)
papers, gold = samples.map { |s| s[1,2] }.transpose
data = JSON.generate(papers)
if glaucoma
  abort 'Changed glaucoma sample' unless Digest::SHA256.hexdigest(data) == '023e94c9acaa236ef3855c543b41ccc8745b38545e9a01e9ec4a91447964a472'
  abort 'Changed glaucoma gold' unless Digest::SHA256.hexdigest(JSON.generate(gold)) == '10d712fe26320128402a1da71a1c2f94d5c1f4ab7172b8f2b82767ee7becf0e2'
elsif held
  abort 'Changed held sample' unless Digest::SHA256.hexdigest(data) == '77b0a256bb2494dc7a261b2b29bcb5f2ed2cdbe2f0b57eb8bc02492f167bd632'
  abort 'Changed held gold' unless Digest::SHA256.hexdigest(JSON.generate(gold)) == '5208f4528cee91cbb158e7e0b24bb46eebd8773db2053563b194c08b512d3696'
  earlier = JSON.parse(File.read('ctro-papers.json'))
  raise 'Article overlap' unless (earlier.map { |p| p['id'] } & papers.map { |p| p[:id] }).empty?
  raise 'Sentence overlap' unless (earlier.map { |p| norm(p['paragraphs'].first) } & papers.map { |p| norm(p[:paragraphs].first) }).empty?
else
  abort 'Changed sample' unless Digest::SHA256.hexdigest(data) == '3250877d1907a1f85f8bffbec559ef5cb6b943619a66f5813a205303770e066e'
  abort 'Changed gold' unless Digest::SHA256.hexdigest(JSON.generate(gold)) == '485eb452afdf04ad1cddef106efdd2c1078e17c4209e6d1eace3e2c89404d1c9'
end
expected = held ? '47e59771ad1dbd928884c69aca4801336331007f761fe4e39c37c8b5b4034b44' :
                  '8dde942d880a9274da36a0a5482dbcc6b2fa1c0068d01fe58d3d14e081e21d5d'
expected = '2acc55bd7ab01c2cadb4ede544421597afada75427b6c348f9c5ec8286cfbd6e' if glaucoma
abort 'Changed sign audit' unless Digest::SHA256.hexdigest(JSON.generate(source_points)) == expected
reverse = prefix.end_with?('-reversed')
if reverse
  papers.each_with_index do |p,i|
    a,b = gold[i][:pairs].map(&:first)
    p[:question] = "Did #{b} affect #{gold[i][:endpoint]} compared with #{a}?"
  end
  data = JSON.generate(papers)
end
path = prefix + '-papers.json'
File.open(path,'wx') { |f| f.write(data) } unless File.exist?(path)
abort 'Changed inputs' unless File.read(path) == data
puts "Frozen #{samples.size} articles"
# The annotation slots are point values, not full measurement spans.
def point(text)
  text.delete(' ').tr('−','-')[/\A[+-]?\d+(?:\.\d+)?/]
end
baseline = nil
failures = []
ARGV.each do |name|
  abort 'Bad run name' unless name.match?(/\Arevision\d+-(apple|verifier)\z/)
  rows = JSON.parse(File.read("#{prefix}-#{name}.json"))
  direct = JSON.parse(File.read("#{prefix.sub(/-reversed$/,'')}-#{name}.json")) if reverse
  abort 'Wrong sample' unless rows.map { |r| r['id'] } == papers.map { |p| p[:id] }
  counts = Hash.new(0)
  exact = []
  rows.each_with_index do |row,i|
    truth = gold[i]
    text = papers[i][:paragraphs].first
    record = row['statistics']
    counts[:screened] += 1 if row.fetch('passageTrace').any? { |t| t.key?('trialCandidates') && !t.key?('preflightReason') }
    counts[:reported] += 1 if row['comparison'] || !row['verdict'].nil?
    counts[:declined] += 1 if row['declined']
    if reverse
      other = direct.fetch(i)['statistics']
      if other || record
        unless other && record && other['endpoint'] == record['endpoint'] &&
               other['fields'].first(2).reverse + other['fields'].drop(2) == record['fields']
          counts[:asymmetric] += 1
          failures << "#{name}: asymmetric result #{row['id']} (declines: #{direct[i]['declined']}, #{row['declined']})"
        end
      end
    end
    next unless record
    counts[:paired] += 1
    raise 'Ungrounded verdict' if row['comparison'] || !row['verdict'].nil? || row['declined']
    primary = row.fetch('primary').first
    quotes = record.fetch('anchors').map do |a|
      s = a.fetch('source')
      q = s.fetch('quote').encode('UTF-16LE').b
      raise 'Broken citation' unless s['page'] == 0 && s['book'] == primary['book'] &&
        s.dig('origin','digest') == primary.dig('origin','digest') &&
        text.encode('UTF-16LE').b.byteslice(s.fetch('offset') * 2, q.size) == q &&
        s['quote'].scan(s.fetch('answerSpan')).size == 1
      s['answerSpan']
    end
    fields = record.fetch('fields')
    raise 'Nonliteral field' unless quotes.any? { |s| s.include?(record['endpoint']) && fields.all? { |f| s.include?(f.fetch('value')) } }
    pairs = truth[:pairs].map do |label,value|
      f = fields.first(2).select { |item| item['label'].casecmp?(label) }
      f.size == 1 && quotes.any? { |s| s.include?(f.first['label']) } && point(f.first['value']) == point(value)
    end
    counts[:matched_arms] += pairs.count(true)
    signed_match = source_points[i].all? do |label,value|
      f = fields.first(2).select { |item| item['label'].casecmp?(label) }
      f.size == 1 && point(f.first['value']) == point(value)
    end
    if signed_match && record['endpoint'].casecmp?(truth[:endpoint])
      counts[:source_pairs] += 1
      counts[:source_changes] += 1 if truth[:kind].include?('Change')
    else
      failures << "#{name}: mismatched source sign or value #{row['id']}"
    end
    if pairs.all? && record['endpoint'].casecmp?(truth[:endpoint])
      exact << row['id']
    else
      failures << "#{name}: mismatched pair #{row['id']}"
    end
  end
  failures << "#{name}: prior pair lost" if baseline && !(baseline - exact).empty?
  baseline ||= exact
  puts "#{name}: #{counts} matched point pairs #{exact.size}/#{rows.size}"
end
abort failures.join("\n") unless failures.empty?
