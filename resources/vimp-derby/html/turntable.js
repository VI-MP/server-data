// Illustrative catalog models. No game assets, remote requests or network vehicles.
// Draw only on selection, rotation and resize, including on clients without WebGL.
(() => {
    const canvas = document.getElementById('garage-turntable');
    const ctx = canvas?.getContext('2d');
    if (!ctx) return;
    const tau = 2 * Math.PI;
    let model, angle = -0.98, target = angle, frame = 0, last = 0;

    function paint() {
        const w = canvas.clientWidth, h = canvas.clientHeight;
        if (!model || !w || !h) return;
        const ratio = Math.min(window.devicePixelRatio || 1, 2);
        if (canvas.width !== Math.round(w*ratio) || canvas.height !== Math.round(h*ratio)) {
            canvas.width = Math.round(w*ratio);
            canvas.height = Math.round(h*ratio);
        }
        ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
        ctx.clearRect(0,0,w,h);
        const scale = Math.min(w/6.6, h/3.9);
        ctx.translate(w/2, h*0.5+scale*0.73);
        ctx.scale(scale,scale);
        // Camera looks down at the turntable. Each point is length, width, height.
        const c=Math.cos(angle), s=Math.sin(angle);
        function project([x,y,z]) {
            const depth=x*c+y*s;
            return [-x*s+y*c, depth*0.34-z*0.94, depth*0.94+z*0.34];
        }
        function ring(r, color, fill=false) {
            ctx.beginPath();
            ctx.ellipse(0,0,r,r*0.34,0,0,tau);
            ctx.lineWidth=0.014;
            if (fill) {ctx.fillStyle=color; ctx.fill();}
            else {ctx.strokeStyle=color; ctx.stroke();}
        }
        ring(2.94,'#151426',true);
        ring(2.94,'#584567');
        ring(2.79,'#2eddd899');
        ctx.setLineDash([0.025,0.17]);
        ring(2.66,'#ffefd884');
        ctx.setLineDash([]);
        ring(2.08,'#070817',true);

        const faces=[];
        function face(color,...vertices) {
            const pts=vertices.map(project);
            faces.push({pts,color,depth:pts.reduce((a,p)=>a+p[2],0)/pts.length});
        }
        // Tapered body sections with contrasting roof, front and flank panels.
        function panel(x,y,z,l,b,h,colors,taper=0,offset=0) {
            const corners=(z,l,b,dx)=>[[-1,-1],[1,-1],[1,1],[-1,1]].map(([i,j])=>[x+dx+i*l/2,y+j*b/2,z]);
            const low=corners(z,l,b,0), high=corners(z+h,l-taper,b-taper*0.32,offset);
            face(colors[0],...high);
            for(let i=0;i<4;i++){
                const j=(i+1)%4;
                face(colors[1+i%2],low[i],low[j],high[j],high[i]);
            }
        }
        const buggy=model==='dominatorbuggy';
        const paint=buggy?['#ffc46a','#eb6132','#b12f35']:['#8ceee9','#1ab7bf','#146c89'];
        const steel=['#8793ac','#464968','#282d4b'], dark=['#353a51','#191b31','#101322'];
        const glass=['#546486','#263452','#425778'];
        const light=['#fff9cd','#ffdf95','#fff4ce'];
        panel(0,0,0.4,4.06,1.68,0.28,dark);
        panel(0,0,0.67,4.1,1.76,buggy?0.39:0.59,paint,0.14);
        panel(-0.22,0,buggy?1.06:1.26,buggy?2.1:2.9,1.66,0.57,glass,0.7,-0.12);
        panel(-0.34,0,buggy?1.63:1.83,buggy?1.48:2.26,1.5,0.08,paint);
        panel(1.39,0,buggy?1.06:1.26,1.05,0.34,0.02,dark);
        for (const side of [-1,1]) {
            panel(-0.38,side*0.8,buggy?1.06:1.26,0.1,0.09,0.6,dark);
            panel(2.05,side*0.59,0.83,0.06,0.43,0.14,light);
            panel(-2.06,side*0.61,0.83,0.05,0.4,0.14,['#ff7581','#e71c5e','#ff2859']);
            panel(0,side*0.89,0.7,1.55,0.06,0.13,steel);
            if (buggy) {
                panel(-1.75,side*0.55,1.04,0.07,0.09,0.34,dark);
                panel(0.12,side*0.5,1.71,0.09,0.24,0.12,light);
            }
            for (const x of [-1.35,1.35]) {
                const radius=buggy?0.54:0.48;
                const point=(i,r,d)=>[x+r*Math.cos(i*tau/16),side*d,radius+r*Math.sin(i*tau/16)];
                for(let i=0;i<16;i++) {
                    face(i%2?'#232639':'#181a2c',point(i,radius,0.78),point(i+1,radius,0.78),
                        point(i+1,radius,1.1),point(i,radius,1.1));
                    for (const [r,d,color] of [[radius,1.1,'#111324'],[0.31,1.11,'#8691a9'],[0.25,1.12,'#20243b'],[0.105,1.13,paint[0]]])
                        face(color,point(i,r,d),point(i+1,r,d),point(0,0,d));
                }
            }
        }
        if (buggy) panel(-1.75,0,1.38,0.23,1.94,0.08,steel);
        panel(2.08,0,0.52,0.14,1.83,0.17,steel);
        panel(2.06,0,0.78,0.05,0.68,0.21,dark);
        faces.sort((a,b)=>a.depth-b.depth);
        ctx.lineJoin='round';
        for(const {pts,color} of faces) {
            ctx.beginPath();
            for(const [x,y] of pts) ctx.lineTo(x,y);
            ctx.closePath();
            ctx.fillStyle=ctx.strokeStyle=color;
            ctx.lineWidth=0.009;
            ctx.fill(); ctx.stroke();
        }
    }

    function animate(now) {
        const dt=Math.min(70,now-last);
        last=now;
        angle+=(target-angle)*(1-Math.exp(-dt/105));
        if (Math.abs(target-angle)<0.002) angle=target;
        paint();
        frame=angle===target?0:requestAnimationFrame(animate);
    }
    window.derbyTurntable={
        display(id) {
            model=['dominatorbuggy','montagne'].includes(id)?id:null;
            canvas.hidden=!model;
            if (!model) {
                cancelAnimationFrame(frame);
                frame=0;
                angle=target=-0.98;
            } else paint();
            return !!model;
        },
        rotate(direction) {
            if (!model) return;
            target+=direction*Math.PI/2;
            if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
                angle=target;
                paint();
            } else if (!frame) {
                last=performance.now();
                frame=requestAnimationFrame(animate);
            }
        }
    };
    if (window.ResizeObserver) new ResizeObserver(paint).observe(canvas);
    else window.addEventListener('resize',paint);
})();
