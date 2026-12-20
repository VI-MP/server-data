const $ = selector => document.querySelector(selector)
const all = selector => document.querySelectorAll(selector)
const search = $('input[type=search]')
let tab = 'body', state, mode = 'models', page = 1, sequence = 0, debounce
function request(name, data) {
    return fetch('https://' + GetParentResourceName() + '/' + name, {
        method: 'POST', headers: {'Content-Type':'application/json'}, body: JSON.stringify(data)
    }).then(r => r.json())
}
function send(action, data = {}) {
    request('edit', {action,...data}).catch(() => { $('#status').textContent = 'Game connection lost' })
}
function shape(values) {
    send('shape',{profile:{...state.profile,...values}})
}
const title = text => text.replaceAll('_',' ')
async function list(scan = false) {
    const ticket = ++sequence
    if (!['models','wear'].includes(tab)) return
    const items = $('#items'), groups = $('#groups')
    const group = groups.value
    let data
    try {
        data = await request('browse',{mode,scan,page,group,search:search.value.trim()})
    } catch {
        if (ticket === sequence) $('#status').textContent = 'Could not read the catalog'
        return
    }
    if (ticket !== sequence || !data.pages) return
    page = data.page
    groups.replaceChildren(new Option('All categories',''))
    for (const name of Object.values(data.groups)) groups.add(new Option(name,name))
    if ([...groups.options].some(o => o.value === group)) groups.value = group
    items.replaceChildren()
    $('#count').textContent = data.total + ' matches · ' + page + ' / ' + data.pages
    $('#prev').disabled = page === 1
    $('#next').disabled = page === data.pages
    for (const row of Object.values(data.items)) {
        const b = document.createElement('button')
        b.textContent = row.slot ? row.group : title(row.id)
        const id = document.createElement('small')
        const distance = row.distance == null ? '' : ' · ' + row.distance + ' m'
        id.textContent = row.slot ? row.id : row.group + distance
        b.append(id)
        b.disabled = state.busy
        b.classList.toggle('on', row.slot ? state.profile.pieces[row.slot] === row.id : state.profile.model === row.id)
        b.onclick = () => row.slot ? send('wear',{id:row.id}) : send('model',{model:row.id})
        items.append(b)
    }
    if (!items.children.length) items.textContent = mode === 'near' ? 'No matching NPCs in range' : 'No matches'
}
function reset(modeName) {
    mode = modeName
    page = 1
    search.value = ''
    $('#groups').replaceChildren()
    $('#near').classList.toggle('on',mode === 'near')
    $('#allModels').classList.toggle('on',mode === 'models')
    list(mode === 'near')
}
function value(input) {
    input.previousElementSibling.textContent = (input.id !== 'height' && +input.value > 0 ? '+' : '') + input.value + '%'
}
function details() {
    const wrap = $('#sliders')
    const pos = wrap.scrollTop
    wrap.replaceChildren()
    for (const key of Object.keys(state.controls).sort()) {
        const label = document.createElement('label')
        label.textContent = title(key)
        const input = document.createElement('input')
        input.type = 'range'
        input.min = -50
        input.max = 50
        input.value = state.profile.detail[key] ?? state.base[key] ?? 0
        input.oninput = () => value(input)
        input.onchange = () => shape({detail:{...state.profile.detail,[key]:+input.value}})
        label.append(document.createElement('output'),input)
        value(input)
        wrap.append(label)
    }
    if (!wrap.children.length) wrap.textContent = 'No named controls on this model'
    wrap.scrollTop = pos
}
function render() {
    document.body.hidden = false
    $('#status').textContent = state.message
    $('#active').textContent = 'Model  /  ' + title(state.profile.model)
    $('#body').hidden = tab !== 'body'
    $('#detail').hidden = tab !== 'detail'
    $('#source').hidden = tab !== 'models'
    $('#clothes').hidden = !['models','wear'].includes(tab)
    $('aside').hidden = !state.camera
    all('[data-tab]').forEach(b => b.classList.toggle('on',b.dataset.tab === tab))
    all('[data-model]').forEach(b => b.classList.toggle('on',b.dataset.model === state.profile.model))
    all('#body input').forEach(input => {input.value = state.profile[input.id]; value(input)})
    if (tab === 'detail') details()
    all('[data-model],input[type=range],[data-action=save],[data-preset],#resetDetail').forEach(b => {b.disabled = state.busy})
    list()
}
window.addEventListener('message', ({data}) => {
    if (data?.action === 'hide') {sequence++; document.body.hidden = true}
    if (data?.action === 'show') {
        const changed = state?.profile.model !== data.profile.model
        state = data
        if (changed && tab === 'wear') {page=1; $('#groups').replaceChildren()}
        render()
    }
})
all('[data-tab]').forEach(b => b.onclick = () => {
    tab=b.dataset.tab
    mode=tab
    page=1
    search.value=''
    $('#groups').replaceChildren()
    $('#allModels').classList.add('on')
    $('#near').classList.remove('on')
    render()
})
all('[data-model]').forEach(b => b.onclick = () => send('model',{model:b.dataset.model}))
all('[data-action]').forEach(b => b.onclick = () => send(b.dataset.action))
const presets = {reset:[100,0,0],lean:[101,-24,10],strong:[105,4,36]}
all('[data-preset]').forEach(b => b.onclick = () => {
    const [height,fat,muscle] = presets[b.dataset.preset]
    shape({height,fat,muscle,detail:{}})
})
$('#resetDetail').onclick = () => shape({detail:{}})
all('#body input').forEach(input => {
    input.oninput = () => value(input)
    input.onchange = () => shape({[input.id]:+input.value})
})
$('#allModels').onclick = () => reset('models')
$('#near').onclick = () => reset('near')
$('#groups').onchange = () => {page=1; list()}
$('#prev').onclick = () => {page--; list()}
$('#next').onclick = () => {page++; list()}
search.oninput = () => {clearTimeout(debounce); debounce=setTimeout(()=>{page=1; list()},180)}
window.onkeydown = e => {if (!document.body.hidden && e.key === 'Escape') send('close')}
