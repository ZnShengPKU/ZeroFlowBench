"""Observed charges and explicitly labelled DeepSeek price ranges, never CLI USD."""
import json
from pathlib import Path
from flowbench.io import write_json

RATES={'source':'https://api-docs.deepseek.com/quick_start/pricing/',
       'verified_date':'2026-11-03','currency':'USD','unit':'per million tokens',
       'deepseek-flash':{'off_peak':{'cache_hit':.003,'cache_miss':.15,'output':.6},
                         'peak':{'cache_hit':.006,'cache_miss':.3,'output':1.2}},
       'note':'Price range avoids guessing peak/holiday billing. Actual billed cost unknown unless provider returns cost.'}


def response_usage(path):
    raw=Path(path).read_text(errors='replace');usage={};finished=False
    if raw.lstrip().startswith('{'):
        try:
            e=json.loads(raw);return e.get('usage',{}),e.get('type')=='message'
        except ValueError:return {},False
    for line in raw.splitlines():
        if not line.startswith('data: '):continue
        try:e=json.loads(line[6:])
        except ValueError:continue
        if e.get('type')=='message_start':usage.update(e.get('message',{}).get('usage',{}))
        if e.get('type')=='message_delta':usage.update(e.get('usage',{}))
        if e.get('type')=='message_stop':finished=True
    return usage,finished


def aggregate(rows,deepseek):
    total={'requests':len(rows),'known_provider_cost_usd':0.,'unknown_cost_requests':0,
           'unknown_usage_requests':0,'input_tokens':0,'output_tokens':0,
           'cache_hit_tokens':0,'estimated_deepseek_usd_range':[0.,0.]}
    for usage,complete in rows:
        if complete and isinstance(usage.get('cost'),(float,int)):total['known_provider_cost_usd']+=usage['cost']
        else:total['unknown_cost_requests']+=1
        if not complete or not usage or not any(k in usage for k in ['output_tokens','completion_tokens']):
            total['unknown_usage_requests']+=1;continue
        # Fall back to OpenAI-compatible prompt_tokens_details.cached_tokens in addition
        # to DeepSeek/Anthropic top-level cache hit token fields.
        hit=(usage.get('prompt_cache_hit_tokens')
             or usage.get('cache_read_input_tokens')
             or (usage.get('prompt_tokens_details') or {}).get('cached_tokens')
             or 0)
        if 'prompt_tokens' in usage:miss=usage.get('prompt_cache_miss_tokens',max(0,usage['prompt_tokens']-hit))
        else:miss=(usage.get('input_tokens') or 0)+(usage.get('cache_creation_input_tokens') or 0)
        output=usage.get('completion_tokens',usage.get('output_tokens',0)) or 0
        total['input_tokens']+=miss+hit;total['output_tokens']+=output;total['cache_hit_tokens']+=hit
        if deepseek:
            for index,rate in enumerate([RATES['deepseek-flash']['off_peak'],RATES['deepseek-flash']['peak']]):
                total['estimated_deepseek_usd_range'][index]+=(miss*rate['cache_miss']+hit*rate['cache_hit']+output*rate['output'])/1e6
    total['actual_total_cost_usd']=total['known_provider_cost_usd'] if not total['unknown_cost_requests'] else None
    if not deepseek:total['estimated_deepseek_usd_range']=None
    return total


def audit(dest,config):
    dest=Path(dest);tr=dest/'planner/transport'
    requests=sorted(tr.glob('request-*.json'))
    planner=[]
    for p in requests:
        response=p.with_name(p.name.replace('request-','response-').replace('.json','.sse'))
        planner.append(response_usage(response) if response.exists() else ({},False))
    execution=[];customer=[]
    # Ledger rows contain trusted provider usage, not agent log token summaries.
    for p in (dest/'execution').rglob('*.jsonl'):
        if not (p.name=='gateway.jsonl' or p.name.startswith('gateway-') or p.name=='customer.jsonl'):continue
        for line in p.read_text(errors='replace').splitlines():
            try:r=json.loads(line)
            except ValueError:continue
            if 'usage' not in r and isinstance(r.get('response'),dict):r['usage']=r['response'].get('usage',{})
            # Unknown or failed requests must not silently disappear from cost.
            if 'usage' not in r:r['usage_unknown']=True
            (customer if p.name=='customer.jsonl' else execution).append((r.get('usage') or {},not r.get('usage_unknown',False) and bool(r.get('usage'))))
    # Match both canonical and dated/versioned DeepSeek Flash model IDs (e.g. deepseek-v4.1-flash-1017).
    planner_model=str(config['planner']['model']).lower()
    is_deepseek_flash='deepseek' in planner_model and 'flash' in planner_model
    record={'planner':aggregate(planner,is_deepseek_flash),
            'executor':aggregate(execution,True),'customer':aggregate(customer,True),
            'pricing':RATES,'includes_failed_calls':True,'unknown_is_not_zero':True,
            'native_claude_cost_estimate_ignored':True,
            'comparison_policy':'report task success together with total spend including failed attempts; price per successful task undefined if no successes'}
    record['known_provider_cost_usd']=sum(record[k]['known_provider_cost_usd'] for k in ['planner','executor','customer'])
    unknown=sum(record[k]['unknown_cost_requests'] for k in ['planner','executor','customer'])
    record['unknown_cost_requests']=unknown
    record['actual_total_cost_usd']=None if unknown else record['known_provider_cost_usd']
    write_json(dest/'cost-audit.json',record)
    return record
