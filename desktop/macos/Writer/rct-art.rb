# RCT-ART gold relations, github.com/jetsunwhitton/RCT-ART at
# b927d688778e82b49429e707bf02da42eb59f9d1. Never load this in the app.
require 'json'
require 'digest'
Dir.chdir(File.join(__dir__,'evaluation'))

def sha(s)
  Digest::SHA256.hexdigest(s)
end

def normalized(s)
  s.downcase.gsub(/[^\p{L}\p{N}]/,'')
end

files=%w[autism blood_cancer cardiovascular_disease diabetes glaucoma solid_tumour_cancer]
raw=files.sort.map { |domain| File.binread("rctart-#{domain}.jsonl") }
abort 'Changed corpus' unless sha(raw.join)=='8db4af1a7c4aa0cbaadf6c3cd747a5ab61695d5caaa562ad1199ec9779f37817'
old_ids={}
previous=Dir.glob('*papers.json').sort.reject { |p| p.start_with?('rctart-', 'ctro-') }.flat_map do |f|
  JSON.parse(File.read(f)).map do |p|
    old_ids[p['id'].to_s]=true unless f.start_with?('ei-')
    normalized(p.fetch('paragraphs').join(' '))
  end
end.join("\n")
pool=Hash.new { |h,k| h[k]=[] }
raw.each do |file|
  file.force_encoding('UTF-8').each_line do |line|
    row=JSON.parse(line)
    id=row['user_data'].to_s[/\A\{'pmid': '(\d+)'\}\z/,1]
    next unless id && !old_ids[id] && row['answer']=='accept'
    text=row.fetch('text')
    key=normalized(text)
    next if key.length<60 || previous.include?(key[0,60]) || previous.include?(key[-60,60])
    spans=row.fetch('spans')
    next unless spans.group_by { |s| s['label'] }.transform_values(&:length)=={'INTV'=>2,'MEAS'=>2,'OC'=>1}
    rel=row.fetch('relations')
    next unless rel.size==4 && rel.map { |r| r['label'] }.sort==%w[A1_RES A2_RES OC_RES OC_RES]
    get=->(s) { text[s.fetch('start')...s.fetch('end')].strip }
    arms=%w[A1_RES A2_RES].map { |k| rel.find { |r| r['label']==k } }
    outcomes=rel.select { |r| r['label']=='OC_RES' }
    next unless arms.all? { |r| r['head_span']['label']=='INTV' && r['child_span']['label']=='MEAS' } &&
                outcomes.all? { |r| r['head_span']['label']=='OC' && r['child_span']['label']=='MEAS' }
    axis=->(links,side) { links.map { |r| r[side].values_at('start','end') }.sort }
    next unless axis[arms,'child_span'].uniq.length==2 && axis[arms,'child_span']==axis[outcomes,'child_span'] &&
                axis[outcomes,'head_span'].uniq.length==1
    arms.reverse! if sha("order:#{id}").hex.odd?
    pairs=arms.map { |r| [get[r['head_span']],get[r['child_span']]] }
    endpoint=get[outcomes.first['head_span']]
    next if pairs.map { |a,_| normalized(a) }.uniq.size!=2 || endpoint.empty?
    next unless pairs.all? { |a,v| !a.empty? && v.match?(/\d/) }
    question="Did #{pairs[0][0]} affect #{endpoint} compared with #{pairs[1][0]}?"
    pool[id]<<[{id:id,paragraphs:[text],question:question},{endpoint:endpoint,pairs:pairs}]
  end
end
prefix=ENV.fetch('PAPER_SET','rctart')
abort 'Unknown RCT-ART set' unless %w[rctart rctart-reversed rctart-held rctart-held-reversed].include?(prefix)
held=prefix.start_with?('rctart-held')
ordered=pool.keys.sort_by { |id| sha('m7trial:'+id) }
selected=held ? ordered.drop(42) : ordered.first(42)
samples=selected.map do |id|
  pool[id].min_by { |p,_| sha(p[:paragraphs].first) }
end
papers,gold=samples.transpose
data=JSON.generate(papers)
if held
  prior=File.read('rctart-papers.json')
  abort 'Original sample changed' unless sha(prior)=='40eadb1939271a5e1289ee1f2f176e4e70c79a7365d657b8caed4a26bf9ef0e7'
  known=JSON.parse(prior)
  abort 'Article overlap' unless selected.size==25 && (selected & known.map { |p| p.fetch('id') }).empty?
  keys=->(set) { set.map { |p| normalized(p['paragraphs'].first) } }
  abort 'Text overlap' unless (keys[known] & keys[JSON.parse(data)]).empty?
  abort 'Holdout inputs changed' unless sha(data)=='dc7cb0480b1526c5b258a7e8a01653574cbb473894d2467cbbc6f3e262f5dcf8'
  abort 'Holdout labels changed' unless sha(JSON.generate(gold))=='bb59077e7bc251c41617d05f036c98d8561297891209de0f948bf3cf61e9fb06'
else
  abort 'Trial inputs changed' unless sha(data)=='40eadb1939271a5e1289ee1f2f176e4e70c79a7365d657b8caed4a26bf9ef0e7'
  abort 'Trial labels changed' unless sha(JSON.generate(gold))=='c0d546ea3c9b52307f04f8b43d6e430ba098d8bdce4434c3adb15e7aaa23fdab'
end
reversed=prefix.end_with?('-reversed')
if reversed
  papers.each_with_index do |p,i|
    a,b=gold[i][:pairs].map(&:first)
    p[:question]="Did #{b} affect #{gold[i][:endpoint]} compared with #{a}?"
  end
  data=JSON.generate(papers)
end
path=prefix+'-papers.json'
File.open(path,'wx') { |f| f.write(data) } unless File.exist?(path)
abort 'Input mismatch' unless File.read(path)==data
puts "Frozen: #{papers.size} of #{pool.size} eligible articles"

# RCT-ART annotates measurement links, not whether a causal claim is
# true. Score both values as a pair. Do not infer direction from numbers.
def comparable(s)
  s.downcase.gsub(/\s+/,'').tr("−","-")
end

failures=[]
baseline=nil
ARGV.each do |name|
  abort 'Invalid archive name' unless name.match?(/\Arevision\d+-(apple|verifier)\z/)
  run=JSON.parse(File.read("#{prefix}-#{name}.json"))
  original=JSON.parse(File.read("#{prefix.sub(/-reversed$/,'')}-#{name}.json")) if reversed
  abort 'Mismatched paper order' unless run.map { |r| r['id'] }==papers.map { |p| p[:id] }
  stats=Hash.new(0)
  exact=[]
  run.each_with_index do |row,i|
    text=papers[i][:paragraphs].first
    truth=gold[i]
    primary=row.fetch('primary')
    stats[:retrieved]+=1 if primary.any? { |e| e['quote'].include?(text) }
    stats[:screened]+=1 if row.fetch('passageTrace').any? { |t| t.key?('trialCandidates') && !t.key?('preflightReason') }
    stats[:reported]+=1 if row['comparison'] || !row['verdict'].nil?
    stats[:provider_declined]+=1 if row['declined']
    # Apply the same value-field contract to both runtimes.
    prior=row['reconstruction']
    record=row['statistics'] || (prior if prior && prior['kind']=='pairedMeasurements')
    if reversed
      direct=original.fetch(i)['statistics']
      if direct || row['statistics']
        raise 'Incorrect arm reversal' unless direct && row['statistics'] &&
          direct.fetch('fields').first(2).reverse==row['statistics'].fetch('fields').first(2) &&
          direct.fetch('fields').drop(2)==row['statistics'].fetch('fields').drop(2) &&
          direct['endpoint']==row['statistics']['endpoint']
        stats[:order_checks]+=1
      end
    end
    next unless record
    stats[:attempted]+=1
    raise 'Unverified numbers leaked into answer' if row['comparison'] || !row['verdict'].nil? || row['declined']
    sources=record.fetch('anchors').map { |a| a.fetch('source') }
    sources.each do |s|
      raise 'Broken attribution' unless s['book']==primary.first['book'] && s['page']==0 &&
        s.dig('origin','digest')==primary.first.dig('origin','digest') &&
        text.encode('UTF-16LE').b.byteslice(s.fetch('offset')*2,s['quote'].encode('UTF-16LE').bytesize)==s['quote'].encode('UTF-16LE').b &&
        s.fetch('quote').scan(s.fetch('answerSpan')).length==1
    end
    literals=sources.map { |s| s.fetch('answerSpan') }
    raise 'Uncited endpoint' unless literals.any? { |s| s.include?(record['endpoint']) }
    if row['statistics']
      record.fetch('fields').drop(2).each do |field|
        label,value=field.values_at('label','value')
        raise 'Uncited qualifier' unless !value.empty? && literals.first.include?(value)
        if label=='Shared unit'
          raise 'Unanchored unit' unless record.fetch('fields').first(2).one? { |f| f.fetch('value').include?(value) }
          stats[:shared_unit]+=1
        end
      end
    end
    pairs=truth[:pairs].map do |arm,value|
      fields=record['fields'].select { |f| comparable(f['label'])==comparable(arm) }
      next false unless fields.length==1
      field=fields.first
      raise 'Nonliteral estimate' unless literals.any? { |s| s.include?(field['value']) && s.include?(field['label']) }
      comparable(field['value'])==comparable(value)
    end
    stats[:exact_arms]+=pairs.count(true)
    if pairs.all? && comparable(record['endpoint'])==comparable(truth[:endpoint])
      exact << row['id']
    else
      failures << "#{name} #{row['id']}: inexact arm, endpoint or measurement span"
    end
  end
  failures << "#{name}: lost prior exact pair" if baseline && !(baseline-exact).empty?
  baseline ||= exact
  puts "#{name}: #{stats}; exact pairs #{exact.size}/#{run.size}"
end
abort failures.join("\n") unless failures.empty?
