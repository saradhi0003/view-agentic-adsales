import sys, json, importlib.util
src=open('/workspace/af-agent/e2e.py').read()
# reuse helpers and checks up to the shared-key check, then custom buyer calls
head=src.split("# unauthorized email")[0]
exec(head)
st,h,j=rpc(KEY,'initialize',{'protocolVersion':'2025-06-18','capabilities':{},'clientInfo':{'name':'t','version':'1'}}); check('MCP initialize (shared key)', st==200 and j['result']['serverInfo']['name']=='view-buyer')

def full_oauth(email):
    redirect='https://claude.ai/api/mcp/auth_callback'
    st,h,b=http('POST', BASE+'/register', {'client_name':'Claude','redirect_uris':[redirect]}); cid=json.loads(b)['client_id']
    check('dynamic client registration '+email, st==201)
    ver=secrets.token_urlsafe(40); chal=base64.urlsafe_b64encode(hashlib.sha256(ver.encode()).digest()).decode().rstrip('=')
    q=urllib.parse.urlencode({'response_type':'code','client_id':cid,'redirect_uri':redirect,'state':'s1','code_challenge':chal,'code_challenge_method':'S256'})
    st,h,b=http('GET', BASE+'/authorize?'+q); check('authorize page '+email, st==200 and 'Email me a sign-in link' in b)
    ctx=html.unescape(re.search(r'name="ctx" value="([^"]+)"',b).group(1))
    st,h,b=http('POST', BASE+'/authorize', {'ctx':ctx,'email':email}, form=True)
    stg,hg,bg=admin('/auth/v1/admin/generate_link',{'type':'magiclink','email':email,'redirect_to':BASE+'/auth/callback?ctx='+urllib.parse.quote(ctx)})
    link=json.loads(bg)['action_link']
    sts,hs,_=sbcall(link, follow=False); loc=hs['Location']
    check('magic-link lands on connector '+email, loc.startswith(BASE+'/auth/callback'), loc.split('#')[0][:80])
    tok=urllib.parse.parse_qs(urllib.parse.urlparse(loc).fragment)['access_token'][0]
    st,h,b=http('GET', BASE+'/auth/callback?ctx='+urllib.parse.quote(ctx)); assert st==200
    st,h,b=http('POST', BASE+'/auth/complete', {'ctx':ctx,'access_token':tok}); red=json.loads(b).get('redirect','')
    qs=urllib.parse.parse_qs(urllib.parse.urlparse(red).query); check('callback returns code '+email, red.startswith(redirect) and 'code' in qs)
    st,h,b=http('POST', BASE+'/token', {'grant_type':'authorization_code','code':qs['code'][0],'client_id':cid,'redirect_uri':redirect,'code_verifier':ver}, form=True)
    at=json.loads(b)['access_token']; check('token '+email, st==200)
    st,h,j=rpc(at,'initialize',{'protocolVersion':'2025-06-18','capabilities':{},'clientInfo':{'name':'claude','version':'1'}}); check('MCP initialize '+email, st==200)
    st,h,j=rpc(at,'tools/list'); check('tools/list '+email, st==200 and j['result']['tools'][0]['name']=='ask_view_seller')
    return at

adv=full_oauth('demo.advertiser@viewdemo.test')
r,sid=ask(adv,"What is the list price for 2M CTV impressions for Brightside Insurance?"); print('  ADV:',r[:170].replace('\n',' ')); check('advertiser Brightside list price $84,000', '84,000' in r and 'unavailable' not in r.lower())
ag=full_oauth('demo.agency@viewdemo.test')
r,sid=ask(ag,'I want a quote for 2M CTV impressions.'); print('  AGENCY no client:',r[:170].replace('\n',' ')); check('agency no client -> asks which', 'which' in r.lower() and 'Bluepeak' in r)
r,_=ask(ag,'Quote 2M CTV impressions for Crestline Bank.'); print('  AGENCY off-list:',r[:200].replace('\n',' ')); check('agency off-list refused', '84,000' not in r and 'list' in r.lower())
r,_=ask(ag,'Quote 2M CTV impressions for Bluepeak Social.'); print('  AGENCY on-list:',r[:170].replace('\n',' ')); check('agency on-list quote', '84,000' in r)
dc=full_oauth('demo.direct@viewdemo.test')
r,_=ask(dc,'Please quote 2M CTV impressions for Capricorn Coffee.'); print('  DIRECT:',r[:170].replace('\n',' ')); check('Capricorn quote $84,000', '84,000' in r and 'unavailable' not in r.lower())
rg=full_oauth('ramaraju.saradhi@gmail.com')
r,_=ask(rg,'Quote 2M CTV impressions for Bluepeak Media.'); print('  RAGHU gmail (agency):',r[:170].replace('\n',' ')); check('Raghu Gmail buyer works', '84,000' in r)
print('SUMMARY', sum(results), '/', len(results))
