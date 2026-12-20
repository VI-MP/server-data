const $ = selector => document.querySelector(selector)
const all = selector => document.querySelectorAll(selector)
const search = $('input[type=search]')
let tab = 'body', state
function send(action, data = {}) {
    fetch('https://' + GetParentResourceName() + '/edit', {
        method: 'POST', headers: {'Content-Type':'application/json'},
        body: JSON.stringify({action,...data})
    }).catch(() => { $('#status').textContent = 'Game connection lost' })
}
function list() {
    const items = $('#items')
    items.replaceChildren()
    if (tab === 'body') return
    const shorts = state.profile.model === 'female'
        ? ['Denim','Chino','Cargo','Track'] : ['Board','Swim 01','Swim 02','Swim 03']
    state.wardrobe[tab].forEach((hash, i) => {
        const name = tab === 'shorts' ? shorts[i] + ' shorts'
            : (tab === 'tops' ? 'Crew tee' : 'Sneakers') + ' · 0' + (i+1)
        const hex = hash.toString(16).toUpperCase().padStart(8,'0')
        if (!(name+' '+hex).toLowerCase().includes(search.value.trim().toLowerCase())) return
        const b = document.createElement('button')
        b.textContent = name
        const id = document.createElement('small')
        id.textContent = hex
        b.append(id)
        b.disabled = state.busy
        b.classList.toggle('on',state.profile[tab] === i+1)
        b.onclick = () => send('wear',{slot:tab,index:i+1})
        items.append(b)
    })
    if (!items.children.length) items.textContent = 'No matching pieces'
}
function value(input) {
    input.previousElementSibling.textContent = (input.id !== 'height' && +input.value > 0 ? '+' : '') + input.value + '%'
}
function render() {
    document.body.hidden = false
    $('#status').textContent = state.message
    $('#body').hidden = tab !== 'body'
    $('#clothes').hidden = tab === 'body'
    $('aside').hidden = !state.camera
    all('[data-tab]').forEach(b => b.classList.toggle('on',b.dataset.tab === tab))
    all('[data-model]').forEach(b => b.classList.toggle('on',b.dataset.model === state.profile.model))
    all('input[type=range]').forEach(input => {input.value = state.profile[input.id]; value(input)})
    all('[data-model],input[type=range],[data-action=save]').forEach(b => {b.disabled = state.busy})
    list()
}
window.addEventListener('message', ({data}) => {
    if (data.action === 'hide') document.body.hidden = true
    if (data.action === 'show') {state = data; render()}
})
all('[data-tab]').forEach(b => b.onclick = () => {tab=b.dataset.tab; search.value=''; render()})
all('[data-model]').forEach(b => b.onclick = () => send('model',{model:b.dataset.model}))
all('[data-action]').forEach(b => b.onclick = () => send(b.dataset.action))
all('input[type=range]').forEach(input => {
    input.oninput = () => value(input)
    input.onchange = () => send('shape',{profile:{...state.profile,[input.id]:+input.value}})
})
search.oninput = list
window.onkeydown = e => {if (!document.body.hidden && e.key === 'Escape') send('close')}
