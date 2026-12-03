"""Prepara el sonido del motor a partir de la grabación del usuario (assets_originales/scania_v8.mp3).

1. Sigue las revoluciones del motor en toda la grabación (línea de encendido del V8).
2. Recorta los tramos buenos: ralentí, carga media (~1000 rpm), carga alta (~1170 rpm),
   retención (sin gas) y el arranque.
3. Los limpia: quita subgraves, chasquidos, ruido de fondo y siseo del mp3, y ecualiza un poco.
4. Iguala el tono de cada tramo a unas rpm fijas (remuestreo variable) y el volumen a lo largo del bucle.
5. Los convierte en bucles sin cortes (fundido del final con el principio) -> sounds/motor_*.ogg
6. La parada del motor se hace con el ralentí real frenándose hasta pararse.

Uso (desde la carpeta del proyecto):  python3 tools/preparar_sonido_motor.py
Necesita: ffmpeg y pip install numpy scipy
Si cambias la grabación, revisa los tiempos de la lista LOOPS (segundos de la grabación).
"""
import os, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_MP3 = os.path.join(ROOT, "assets_originales", "scania_v8.mp3")
TMP = tempfile.mkdtemp()
MONO = os.path.join(TMP, "mono.wav")
FULL = os.path.join(TMP, "full.wav")
import numpy as np, scipy.io.wavfile as wf, scipy.signal as sg, subprocess


def track_rpm():
    """Sigue la línea de encendido del V8 (rpm/15 Hz) a lo largo de la grabación."""
    sr,x=wf.read(MONO); x=x.astype(np.float32)/32768
    y=sg.resample_poly(x,1,10); fs=sr/10
    nper=2048; hop=int(fs*0.05)
    f,t,Z=sg.stft(y,fs,nperseg=nper,noverlap=nper-hop,boundary=None)
    M=20*np.log10(np.abs(Z)+1e-7)
    # candidate firing freq grid (log spaced) 30..170 Hz
    fg=np.exp(np.linspace(np.log(30),np.log(170),300))
    # salience: firing line + its 2nd harmonic + half harmonic penalty
    def at(fr): return np.interp(fr,f,np.arange(len(f)))
    S=np.zeros((len(fg),M.shape[1]))
    for i,c in enumerate(fg):
        k=lambda fr: M[int(round(at(fr)))]
        S[i]=k(c)+0.5*k(2*c)+0.3*k(3*c) - 0.4*k(1.5*c)
    S=(S-S.mean(0))/ (S.std(0)+1e-6)
    # viterbi
    n=len(fg); T=S.shape[1]
    step=np.log(fg[1]/fg[0])
    jump=np.abs(np.arange(n)[:,None]-np.arange(n)[None,:])
    pen=0.08*jump  # cost per grid step
    D=S[:,0].copy(); B=np.zeros((n,T),dtype=np.int32)
    for j in range(1,T):
        cand=D[None,:]-pen
        B[:,j]=cand.argmax(1); D=cand.max(1)+S[:,j]
    path=np.zeros(T,dtype=int); path[-1]=D.argmax()
    for j in range(T-1,0,-1): path[j-1]=B[path[j],j]
    fire=fg[path]; rpm=fire*15
    lvl=M[(f>20)&(f<500)].mean(0)
    
    return t, rpm, lvl


SRC=FULL; OUT=os.path.join(ROOT,'sounds'); os.makedirs(OUT,exist_ok=True)
SR=44100
subprocess.run(['ffmpeg','-v','error','-y','-i',SRC_MP3,'-ac','1','-ar','22050',MONO],check=True)
subprocess.run(['ffmpeg','-v','error','-y','-i',SRC_MP3,'-ar','44100',FULL],check=True)
t_tr,rpm_tr,_=track_rpm()

def clean(a,b,name):
    """Recorta y limpia: subgraves, ruido de fondo, chasquidos y siseo del mp3."""
    tmp=os.path.join(TMP,'seg_%s.wav'%name)
    af=("highpass=f=24:poles=2,adeclick,"
        "afftdn=nr=14:nf=-48:tn=1,"
        "lowpass=f=10500,"
        "equalizer=f=3200:t=q:w=1.2:g=-2.5,"   # menos aspereza
        "equalizer=f=90:t=q:w=1.0:g=1.5")       # cuerpo del V8
    subprocess.run(['ffmpeg','-v','error','-y','-ss',str(a),'-t',str(b-a),'-i',SRC,'-ac','1','-ar',str(SR),'-af',af,tmp],check=True)
    sr,x=wf.read(tmp); return x.astype(np.float64)/32768

def flatten(x,a,target):
    """Iguala el tono a unas rpm fijas siguiendo la línea de encendido (remuestreo variable)."""
    tt=a+np.arange(len(x))/SR
    sel=(t_tr>=a-1)&(t_tr<=a+len(x)/SR+1)
    r=sg.medfilt(rpm_tr[sel],9); r=sg.savgol_filter(r,min(41,(len(r)//2)*2-1),2)
    rr=np.interp(tt,t_tr[sel],r)
    speed=target/rr
    pos=[0.0]; p=0.0; out_n=int(len(x)/speed.mean())-10
    idx=np.cumsum(np.interp(np.arange(out_n),np.arange(len(speed)),speed))
    idx=idx[idx<len(x)-2]
    return np.interp(idx,np.arange(len(x)),x)

def make_loop(x,length,fade):
    """Bucle sin cortes: el final se funde con el principio (potencia constante)."""
    n=int(length*SR); f=int(fade*SR)
    # busca el mejor punto de corte cerca de n (máxima correlación con el inicio)
    ref=x[:f]; best=n; bc=-1
    for c in range(n-int(0.15*SR),n+int(0.15*SR),8):
        if c+f>len(x): break
        seg=x[c:c+f]; cc=np.dot(seg,ref)/(np.linalg.norm(seg)*np.linalg.norm(ref)+1e-9)
        if cc>bc: bc=cc; best=c
    y=x[:best].copy()
    k=np.linspace(0,1,f); fin=k; fout=1-k   # fundido lineal (las dos partes se parecen)
    y[:f]=x[:f]*fin+x[best:best+f]*fout
    return y,bc

def even(x,win=0.6):
    """Iguala el volumen a lo largo del bucle (quita subidas y bajadas de la grabación)."""
    w=int(win*SR); e=np.sqrt(np.convolve(x**2,np.ones(w)/w,'same')+1e-10)
    g=np.median(e)/e; g=np.clip(g,0.5,2.0)
    return x*g

def level(x,db):
    rms=np.sqrt(np.mean(x**2)); x=x*(10**(db/20)/rms)
    pk=np.abs(x).max()
    if pk>0.97: x=np.tanh(x/0.97*1.0)*0.97 if pk<1.3 else x*0.97/pk
    return x

def save(x,name,q=5):
    wav=os.path.join(OUT,name+'.wav')
    wf.write(wav,SR,(np.clip(x,-1,1)*32767).astype(np.int16))
    subprocess.run(['ffmpeg','-v','error','-y','-i',wav,'-c:a','libvorbis','-q:a',str(q),os.path.join(OUT,name+'.ogg')],check=True)
    os.remove(wav)
    print(name, '%.2fs'%(len(x)/SR), os.path.getsize(os.path.join(OUT,name+'.ogg'))//1024,'KB')

info={}
# --- Bucles (rpm de la grabación -> nota en el juego)
loops=[('motor_ralenti',962.7,975.6,500,6.0,-20),
       ('motor_carga_media',490.9,499.4,1000,6.5,-17),
       ('motor_carga_alta',399.2,406.6,1170,4.5,-16),
       ('motor_retencion',702.7,707.8,1090,3.6,-21)]
for name,a,b,target,L,db in loops:
    x=clean(a,b,name)
    y=even(flatten(x,a,target))
    lp,c=make_loop(y,L,0.45)
    save(level(lp,db),name)
    info[name]=target
    print('   corr bucle %.2f'%c)

# --- Arranque (tal cual, termina fundiéndose)
x=clean(3.0,6.6,'arranque')
n=len(x); fo=int(0.5*SR); x[-fo:]*=np.cos(np.linspace(0,np.pi/2,fo))
fi=int(0.01*SR); x[:fi]*=np.linspace(0,1,fi)
save(level(x,-17),'motor_arranque')

# --- Parada: el ralentí real frenando hasta pararse (las últimas explosiones se espacian)
x=clean(962.7,975.6,'parada')
dur=1.6; n=int(dur*SR)
tt=np.arange(n)/SR
speed=np.clip(1.0-(tt/dur)**1.6,0.04,1.0)          # las rpm caen hasta pararse
idx=np.cumsum(speed); idx=idx[idx<len(x)-2]
y=np.interp(idx,np.arange(len(x)),x)
env=np.clip(1.0-(np.arange(len(y))/len(y))**2.2,0,1)
# golpe final de la cabina al pararse (sacudida grave)
thud_t=np.arange(int(0.35*SR))/SR
thud=np.sin(2*np.pi*38*thud_t)*np.exp(-thud_t*11)*0.5
z=np.zeros(len(y)+len(thud)); z[:len(y)]=y*env; z[len(y)-int(0.1*SR):len(y)-int(0.1*SR)+len(thud)]+=thud*np.sqrt(np.mean(y**2))*3
tail=int(0.2*SR); z[-tail:]*=np.linspace(1,0,tail)
save(level(z,-18),'motor_parada')
print(info)
