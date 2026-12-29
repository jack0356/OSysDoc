# Sahneler.xaml: sol alttaki uc animasyon. Her sahne 200x150 birimlik bir tuval ve tek bir donen film.
import math,random
random.seed(7)
SAHNELER=[]
TUR='#1FA3B0'; TURK='#167C87'; TUN='#E67E26'; TUNK='#B85F17'; KIR='#C93C39'; TEN='#E9B98F'; TENK='#D49C70'; CEL='#7C858F'; CELK='#4F565E'; KOY='#33383D'; BEY='#E8ECEF'
f=lambda v:('%.2f'%v).rstrip('0').rstrip('.')
YUM=' KeySpline="0.4,0 0.6,1"'
adi=lambda a:f'x:Name="{a}" ' if a else ''
class Sahne:
    def __init__(s,ad,sure): s.ad=ad; s.sure=sure; SAHNELER.append(s); s.o=[]; s.film=[]; s.n=0; s.on=False   # on: yuz kullaniciya donuk
    def __iadd__(s,x): s.o.append(x); return s
    def cizgi(s,p,renk,kal,ad=''): s.o.append(f'<Polyline {adi(ad)}Points="{" ".join(f(a)+","+f(b) for a,b in p)}" Stroke="{renk}" StrokeThickness="{kal}" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round"/>')
    def hat(s,ad,a,b,renk,kal): s.o.append(f'<Line x:Name="{ad}" X1="{f(a[0])}" Y1="{f(a[1])}" X2="{f(b[0])}" Y2="{f(b[1])}" Stroke="{renk}" StrokeThickness="{kal}" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>')
    def daire(s,x,y,r,renk,ek='',ry=None): ry=ry or r; s.o.append(f'<Ellipse Canvas.Left="{f(x-r)}" Canvas.Top="{f(y-ry)}" Width="{f(2*r)}" Height="{f(2*ry)}" Fill="{renk}" {ek}/>')
    def kutu(s,x,y,e,b,renk,r=0,ek=''): s.o.append(f'<Rectangle Canvas.Left="{f(x)}" Canvas.Top="{f(y)}" Width="{f(e)}" Height="{f(b)}" RadiusX="{r}" RadiusY="{r}" Fill="{renk}" {ek}/>')
    def yol(s,d,renk='{x:Null}',ek=''): s.o.append(f'<Path Data="{d}" Fill="{renk}" {ek}/>')
    def ac(s,ad,don='',mer=None):   # adli grup: kayma (Kay), donme (Don), olcek (Olc)
        m=f' CenterX="{mer[0]}" CenterY="{mer[1]}"' if mer else ''
        s.o.append(f'<Canvas x:Name="{ad}"><Canvas.RenderTransform><TransformGroup><ScaleTransform x:Name="{ad}Olc"{m}/><RotateTransform x:Name="{ad}Don"{m}/><TranslateTransform x:Name="{ad}Kay"/></TransformGroup></Canvas.RenderTransform>')
    def kapa(s): s.o.append('</Canvas>')
    def an(s,ad,oz,k,sure=None,bas=0,yum=True):   # k: (saniye, deger) listesi; film boyunca yinelenir
        sure=sure or s.sure
        kk=''.join(f'<{"Spline" if yum else "Linear"}DoubleKeyFrame KeyTime="0:0:{f(t)}" Value="{f(v)}"{YUM if yum else ""}/>' for t,v in k)
        s.film.append(f'<DoubleAnimationUsingKeyFrames Storyboard.TargetName="{ad}" Storyboard.TargetProperty="{oz}" Duration="0:0:{f(sure)}" BeginTime="0:0:{f(bas)}" RepeatBehavior="Forever">{kk}</DoubleAnimationUsingKeyFrames>')
    def yaz(s): return f'<Viewbox x:Name="{s.ad}" Stretch="Uniform" Visibility="Collapsed" Tag="{f(s.sure)}"><Viewbox.Resources><Storyboard x:Key="{s.ad}Film" Duration="0:0:{f(s.sure)}" Timeline.DesiredFrameRate="24">{"".join(s.film)}</Storyboard></Viewbox.Resources><Canvas Width="200" Height="150">{"".join(s.o)}</Canvas></Viewbox>'
def isik(r,g,b,a): return f'<RadialGradientBrush><GradientStop Color="#{a:02X}{r:02X}{g:02X}{b:02X}" Offset="0"/><GradientStop Color="#00{r:02X}{g:02X}{b:02X}" Offset="1"/></RadialGradientBrush>'
def hale(x,y,r,fir,ad): return f'<Ellipse x:Name="{ad}" Canvas.Left="{f(x-r)}" Canvas.Top="{f(y-r)}" Width="{2*r}" Height="{2*r}"><Ellipse.Fill>{fir}</Ellipse.Fill></Ellipse>'
def yuz(s,x,y,goz):   # saga bakan yuz
    if s.on: return onyuz(s,x,y,goz)
    s.daire(x,y,13,TEN); s.daire(x+12.5,y+2,2.6,TEN); s.daire(x-3,y+2,2.6,TENK)
    s+=f'<Ellipse x:Name="{goz}" Canvas.Left="{f(x+5)}" Canvas.Top="{f(y-3.5)}" Width="3" Height="4.4" Fill="#2A2A2A" RenderTransformOrigin="0.5,0.5"><Ellipse.RenderTransform><ScaleTransform x:Name="{goz}Olc"/></Ellipse.RenderTransform></Ellipse>'
    s.yol(f'M{f(x+3)},{f(y+6)} Q{f(x+7)},{f(y+9.5)} {f(x+10.5)},{f(y+6)}',ek='Stroke="#8A4A3A" StrokeThickness="1.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round"')
def onyuz(s,x,y,goz):   # kullaniciya bakan, konusan yuz
    s.daire(x-12.5,y+2,2.6,TENK); s.daire(x+13,y+2,2.6,TENK); s.daire(x,y,13,TEN); s.daire(x-6.5,y+4.5,2.4,'#E59A80'); s.daire(x+8.5,y+4.5,2.4,'#E59A80')
    s.ac(goz,mer=(x+1,y-1))
    for a in (-4.5,6): s.daire(x+a,y-1,1.7,'#2A2A2A',ry=2.4)
    s.kapa(); s.ac('Agiz',mer=(x+1,y+5)); s.yol(f'M{f(x-3.5)},{f(y+4.6)} H{f(x+5.5)} Q{f(x+4.5)},{f(y+10.4)} {f(x+1)},{f(y+10.4)} Q{f(x-2.5)},{f(y+10.4)} {f(x-3.5)},{f(y+4.6)} Z','#8A3A32'); s.kapa()
    s.an('AgizOlc','ScaleY',[(0,1)]+[(.18*i,(.45,1,.65,.95)[i%4]) for i in range(1,18)]+[(3.3,.8),(4.8,1)])
def zemin(s): s.daire(100,140,92,'#1B1D1F',ry=6)


# ---- ortak parcalar
def yumusak(yol):   # [(sn,(x,y))] -> ara noktalar; duran yerde ek nokta yok
    K=[yol[0]]
    for (t0,p0),(t1,p1) in zip(yol,yol[1:]):
        d=math.dist(p0,p1); n=max(1,min(12,int(d/2.5)))
        for i in range(1,n+1): q=i/n; e=q*q*(3-2*q); K.append((t0+(t1-t0)*q,(p0[0]+(p1[0]-p0[0])*e,p0[1]+(p1[1]-p0[1])*e)))
    return K
def dirsek2(om,h,L1,L2,bk=1):
    d=math.dist(om,h); assert d<L1+L2,('kol yetismiyor',om,h,round(d,1)); d=max(d,abs(L1-L2)+.5)
    a=math.atan2(h[1]-om[1],h[0]-om[0]); q=math.acos(max(-1,min(1,(L1*L1+d*d-L2*L2)/(2*L1*d)))); return (om[0]+L1*math.cos(a+bk*q),om[1]+L1*math.sin(a+bk*q))
def kol(s,ad,om,K,renk,kenar,kal=9.5,L1=24,L2=24,bk=1,omuz=None):   # omuz sabit kalir, dirsek ve el hesaplanir
    dz=[dirsek2(om,p,L1,L2,bk) for _,p in K]; d0=dz[0]; h0=K[0][1]
    for no in '12': s.o.append(f'<Line '+' '.join(f'{e}="{{Binding {e}, ElementName={ad}R{no}}}"' for e in ('X1','Y1','X2','Y2'))+f' Stroke="{kenar}" StrokeThickness="{f(kal+2)}" StrokeStartLineCap="Round" StrokeEndLineCap="Round"/>')
    s.hat(ad+'R1',om,d0,renk,kal); s.hat(ad+'R2',d0,h0,renk,kal)
    if omuz: s.daire(om[0]-1.5,om[1]-1,kal/2+.9,omuz)   # omuz govdeyle kaynasir
    if len(K)>1:
        for ek in 'R':
            for i,e in enumerate('XY'):
                s.an(f'{ad}{ek}1',e+'2',[(t,z[i]) for (t,_),z in zip(K,dz)],yum=False); s.an(f'{ad}{ek}2',e+'1',[(t,z[i]) for (t,_),z in zip(K,dz)],yum=False); s.an(f'{ad}{ek}2',e+'2',[(t,p[i]) for t,p in K],yum=False)
def takip(s,ad,K,ofs=(0,0)):
    for i,e in enumerate('XY'): s.an(ad+'Kay',e,[(t,p[i]+ofs[i]) for t,p in K],yum=False)
def el(s,renk,koyu,r=5): s.daire(0,0,r+.9,koyu); s.daire(0,0,r,renk)
def yildiz(s,ad,x,y,r,z,renk='#FFF3C4'):
    s.ac(ad,mer=(x,y)); s.yol(f'M{f(x)},{f(y-r)} Q{f(x+r*.14)},{f(y-r*.14)} {f(x+r)},{f(y)} Q{f(x+r*.14)},{f(y+r*.14)} {f(x)},{f(y+r)} Q{f(x-r*.14)},{f(y+r*.14)} {f(x-r)},{f(y)} Q{f(x-r*.14)},{f(y-r*.14)} {f(x)},{f(y-r)} Z',renk); s.kapa()
    k=[(0,0)]
    for t in z: k+=[(t,0),(t+.22,1),(t+.6,0)]
    k+=[(s.sure,0)]
    for o in ('ScaleX','ScaleY'): s.an(ad+'Olc',o,k)
    s.an(ad+'Don','Angle',[(0,0),(s.sure,180)],yum=False)
def gorun(s,ad,k): s.an(ad,'Opacity',k,yum=False)
def bacak(s,x,renk,koyu,bot): s.cizgi([(x-6,102),(x-8,130)],koyu,12); s.cizgi([(x+5,102),(x+8,130)],renk,12); s.cizgi([(x-9,135),(x-1,135)],bot,8); s.cizgi([(x+7,135),(x+16,135)],bot,8)

# ---- SAGLIK: 1 muayene, 2 igne, 3 iyilesti. Ayni doktor, ayni bilgisayar.
def bilgisayar(s,hasta,iyi):   # hasta/iyi: iki yuzun saydamlik cizelgesi
    s.kutu(112,102,80,6,CELK,2); s.cizgi([(122,108),(122,136)],CELK,4.5); s.cizgi([(182,108),(182,136)],CELK,4.5)
    s.ac('Pc',mer=(152,102)); s.kutu(146,90,12,10,CEL); s.kutu(136,98,32,4.5,CEL,2); s.kutu(113,38,78,54,CEL,5); s.kutu(117,42,70,46,'#0F3A41',2.5)
    if iyi:
        s.ac('Iyi'); s.daire(130,66,3.6,'#1F6B73'); s.daire(174,66,3.6,'#1F6B73')
        for x in (138,166): s.yol(f'M{x-4.5},59 Q{x},51 {x+4.5},59',ek='Stroke="#BFF6FF" StrokeThickness="3" StrokeStartLineCap="Round" StrokeEndLineCap="Round"')
        s.yol('M144,66 Q152,77 160,66 Z','#BFF6FF','Stroke="#BFF6FF" StrokeThickness="2" StrokeLineJoin="Round"'); s.kapa(); gorun(s,'Iyi',iyi)
        nabiz(s,'Ny','#4FE0A0',[(121,82),(140,82),(144,77),(148,86),(152,74),(156,87),(160,82),(183,82)],1.3); 
        gorun(s,'Ny',iyi)
    if hasta:
        s.ac('Has'); s.kutu(117,42,70,46,'#47282E',2.5); s.daire(130,67,4,'#7A3438'); s.daire(174,67,4,'#7A3438')
        for x in (138,166):
            s.daire(x,58,4,'#F3D9C4'); s.daire(x-.8,59.2,1.9,'#47282E'); s.kutu(x-5,52.5,10,4.6,'#47282E'); s.cizgi([(x-4.4,57.2),(x+4.4,57.2)],'#F3D9C4',1.6)
        s.yol('M144,72 Q147,67.5 150,70.5 T156,69.5 T160,72',ek='Stroke="#F3D9C4" StrokeThickness="2.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"')
        s.cizgi([(157,71),(171,77.5)],'#D9DEE2',4.4); s.cizgi([(159,72),(168,76)],KIR,1.8); s.daire(172,78,3.4,KIR); s.kapa(); gorun(s,'Has',hasta)
        nabiz(s,'Nh','#E9756D',[(121,83),(131,83),(134,80),(137,85),(141,83),(150,83),(153,81),(156,84),(183,83)],2.2); gorun(s,'Nh',hasta)
    s.kapa()
def nabiz(s,ad,renk,p,sn):
    u=sum(math.dist(a,b) for a,b in zip(p,p[1:]))/2
    s+=f'<Polyline x:Name="{ad}" Points="{" ".join(f(a)+","+f(c) for a,c in p)}" Stroke="{renk}" StrokeThickness="2" StrokeLineJoin="Round" StrokeDashArray="{f(u*.4)} {f(u*1.1)}" StrokeDashOffset="{f(u*.4)}"/>'
    s.an(ad,'StrokeDashOffset',[(0,u*.4),(sn,-u*1.1)],sn,0,False)
def ter(s,son):
    for i,(x,y) in enumerate(((120,36),(186,35),(178,30))):
        ad=f'Ter{i}'; s.ac(ad); s.yol(f'M{x},{y-5} Q{x+3.4},{y+.5} {x},{y+2.4} Q{x-3.4},{y+.5} {x},{y-5} Z','#7FD3E8'); s.kapa()
        s.an(ad+'Kay','Y',[(0,-2),(1.4,12)],1.4,i*.45,False); s.an(ad,'Opacity',[(0,0),(.2,.9),(1,.9),(1.4,0)],1.4,i*.45,False)
def doktor(s,bas,goz):
    s.cizgi([(50,72),(39,90),(44,104)],'#AEB7BE',11); s.cizgi([(50,72),(39,90),(44,104)],'#D3D9DD',9)   # arkadaki kol
    bacak(s,57,'#40464C',KOY,'#6B4A2F')
    s.yol('M47,67 Q49,62 57,62 Q66,62 68,67 L74,116 L42,116 Z',BEY); s.yol('M52,62 L58,80 L64,62 Z',TUR); s.cizgi([(58,80),(58.5,115)],'#BFC7CD',1.4); s.kutu(47,92,9,1.6,'#C9D0D5'); 
    s.kutu(35,100,17,22,'#7A5533',2); s.kutu(37,104,13,16,BEY,1); s.kutu(40,98.5,7,4,CEL,1); s.daire(45,103,4.6,TEN)
    for y in (109,112.5,116): s.cizgi([(39.5,y),(47.5,y)],CEL,1)
    s.ac('Bas',mer=(58,56)); s.kutu(53,52,9,11,TENK,3); yuz(s,58,42,'Goz'); s.yol('M44,44 Q43,27 59,27 Q71,28 71,37 Q62,32 54,36 Q50,38 49,46 Z','#5B4636'); s.cizgi([(45.5,37),(70,33.5)],KOY,2.4); s.daire(66,31,5.4,'#C7CED4'); s.daire(66,31,1.7,'#2B2F33'); s.kapa()
    s.an('BasDon','Angle',bas); s.an('GozOlc','ScaleY',goz,yum=False)
def boru(s,K=None):   # stetoskop: boyunda asili, K verilirse ucu eli izler
    s.yol('M51,57 Q50,72 57,78 Q66,74 65,57',ek='Stroke="#23272B" StrokeThickness="3.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round"'); s.yol('M51,57 Q50,72 57,78 Q66,74 65,57',ek=f'Stroke="{TUN}" StrokeThickness="2.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"')
    if not K: s.cizgi([(57,78),(57,88)],TUN,2.2); s.daire(57,90,3.8,CEL); return
    x,y=K[0][1]
    for ad,r,k in (('Bk','#23272B',3.6),('Br',TUN,2.2)):
        s+=f'<Path Stroke="{r}" StrokeThickness="{k}" StrokeStartLineCap="Round"><Path.Data><PathGeometry><PathFigure StartPoint="57,78"><QuadraticBezierSegment x:Name="{ad}" Point1="{f((57+x)/2)},{f(max(78,y)+22)}" Point2="{f(x)},{f(y)}"/></PathFigure></PathGeometry></Path.Data></Path>'
        for oz,g in (('Point1',lambda p:((57+p[0])/2,max(78,p[1])+22)),('Point2',lambda p:p)):
            kk=''.join(f'<LinearPointKeyFrame KeyTime="0:0:{f(t)}" Value="{f(g(p)[0])},{f(g(p)[1])}"/>' for t,p in K)
            s.film.append(f'<PointAnimationUsingKeyFrames Storyboard.TargetName="{ad}" Storyboard.TargetProperty="{oz}" Duration="0:0:{f(s.sure)}" RepeatBehavior="Forever">{kk}</PointAnimationUsingKeyFrames>')
OM=(64,71); KOLR=dict(renk=BEY,kenar='#BFC7CD',kal=10,omuz=BEY)

s=Sahne('SSaglik1',8); zemin(s); bilgisayar(s,[(0,1),(8,1)],None); ter(s,8)
s.an('PcKay','X',[(i*.12,(-1)**i*.6) for i in range(9)]+[(2.4,0)],2.4,yum=False)
doktor(s,[(0,0),(1.2,5),(2.6,6),(3.6,2),(4.4,7),(5.8,6),(6.8,-4),(8,0)],[(0,1),(1.5,1),(1.6,.12),(3,.12),(3.1,1),(4.5,1),(4.6,.12),(6,.12),(6.1,1),(8,1)])
K=yumusak([(0,(92,88)),(1.1,(106,62)),(3,(106,62)),(3.6,(100,68)),(4.2,(106,79)),(6,(106,79)),(7,(92,88)),(8,(92,88))])
boru(s,K); kol(s,'Kl',OM,K,**KOLR)
s.ac('El'); s.kutu(4,-6.5,4.5,13,CEL,2); s.kutu(7,-7.5,2,15,'#A9B2BA',1); el(s,TEN,TENK); s.cizgi([(0,-3),(4.5,-5)],TEN,3); s.kapa(); takip(s,'El',K)
for i in range(2):
    ad=f'Ses{i}'; s.ac(ad); s.yol(f'M{119+i*5},{54-i*3} Q{124+i*6.5},62 {119+i*5},{70+i*3}',ek='Stroke="#FFD9A8" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round"'); s.kapa()
    gorun(s,ad,[(0,0),(1.2,0)]+[(1.3+j*.45+i*.12+d,v) for j in range(4) for d,v in ((0,0),(.1,.9),(.3,0))]+[(3.3,0),(4.2,0)]+[(4.4+j*.45+i*.12+d,v) for j in range(3) for d,v in ((0,0),(.1,.9),(.3,0))]+[(8,0)]); s.an(ad+'Kay','Y',[(0,0),(3.5,0),(3.6,17),(7,17),(7.1,0),(8,0)],yum=False)

s=Sahne('SSaglik2',8); zemin(s); bilgisayar(s,[(0,1),(3.8,1),(5,0),(8,0)],[(0,0),(3.8,0),(5,1),(8,1)])
s.an('PcKay','X',[(0,0),(2,0),(2.1,1.6),(2.2,-1),(2.35,.6),(2.5,0),(8,0)],yum=False); s.an('PcKay','Y',[(0,0),(5,0),(5.25,-6),(5.5,0),(5.7,-3),(5.9,0),(8,0)])
doktor(s,[(0,0),(1.6,4),(3.6,4),(5,-4),(6,4),(7,-2),(8,0)],[(0,1),(5,1),(5.1,.1),(5.2,1),(8,1)]); boru(s)
K=yumusak([(0,(84,78)),(.6,(84,74)),(1.9,(91,66)),(4,(91,66)),(5,(82,80)),(8,(82,80))]); 
s.ac('Ig'); s.cizgi([(16,0),(25,0)],'#D9DEE2',1.4); s.kutu(-4,-4.6,20,9.2,'#E8F4F6',2,'Opacity="0.95"'); s.ac('Siv',mer=(15,0)); s.kutu(-1,-3.4,16,6.8,'#19C2CE',1); s.kapa()
for x in (3,7,11): s.cizgi([(x,-4),(x,-1.6)],CELK,.9)
s.ac('Pis'); s.cizgi([(-13,0),(-2,0)],CEL,2.4); s.cizgi([(-13,-4.5),(-13,4.5)],CEL,3); s.kutu(-3,-3.6,2.6,7.2,CELK,.5); s.kapa(); s.kapa(); takip(s,'Ig',K,(0,-6))
s.an('SivOlc','ScaleX',[(0,1),(2.3,1),(3.8,.05),(8,.05)]); s.an('PisKay','X',[(0,0),(2.3,0),(3.8,14),(8,14)])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); el(s,TEN,TENK); s.cizgi([(-1,-3),(2,-5.5)],TEN,3.2); s.kapa(); takip(s,'El',K)
s.ac('Yara',mer=(122,47)); s+='<Canvas><Canvas.RenderTransform><RotateTransform Angle="-32" CenterX="122" CenterY="47"/></Canvas.RenderTransform>'; s.kutu(112,43.5,20,7,'#E9B98F',3.5); s.kutu(118.5,43.5,7,7,'#F6DCC2'); s.kapa(); s.kapa()
for o in ('ScaleX','ScaleY'): s.an('YaraOlc',o,[(0,0),(4,0),(4.25,1.25),(4.45,1),(8,1)])
for i,(x,y,t) in enumerate(((108,34,5.1),(196,40,5.4),(152,28,5.7))): yildiz(s,f'Y{i}',x,y,6,[t,t+1],'#8FE9D0')

s=Sahne('SSaglik3',8); zemin(s); bilgisayar(s,None,[(0,1),(8,1)])
s.ac('Yara2'); s+='<Canvas><Canvas.RenderTransform><RotateTransform Angle="-32" CenterX="122" CenterY="47"/></Canvas.RenderTransform>'; s.kutu(112,43.5,20,7,'#E9B98F',3.5); s.kutu(118.5,43.5,7,7,'#F6DCC2'); s.kapa(); s.kapa()
zy=[(0,0),(.3,-9),(.6,0),(.8,-4),(1,0),(2,0)]; s.an('PcKay','Y',zy,2); s.an('Yara2Kay','Y',zy,2); s.an('PcOlc','ScaleY',[(0,1),(.3,1.03),(.62,.95),(.8,1),(2,1)],2)
for i,(x,y,r) in enumerate(((128,30,1),(154,26,1.3),(178,30,.9))):
    ad=f'Kp{i}'; s.ac(ad,mer=(x,y)); s+=f'<Canvas><Canvas.RenderTransform><TransformGroup><ScaleTransform ScaleX="{r*.5}" ScaleY="{r*.5}"/><TranslateTransform X="{x}" Y="{y}"/></TransformGroup></Canvas.RenderTransform>'; s.yol('M0,10 C-14,0 -12,-11 -5,-11 C-2,-11 0,-8 0,-6 C0,-8 2,-11 5,-11 C12,-11 14,0 0,10 Z',KIR); s.kapa(); s.kapa()
    s.an(ad+'Kay','Y',[(0,6),(2.4,-18)],2.4,i*.7,False); s.an(ad+'Kay','X',[(0,0),(.8,3),(1.6,-3),(2.4,0)],2.4,i*.7); s.an(ad,'Opacity',[(0,0),(.3,1),(1.6,1),(2.4,0)],2.4,i*.7,False)
doktor(s,[(0,0),(.6,-5),(1.4,4),(2.2,-5),(3,4),(4,-3),(6,3),(8,0)],[(0,1),(2,1),(2.1,.1),(2.2,1),(5,1),(5.1,.1),(5.2,1),(8,1)]); boru(s)
K=yumusak([(0,(82,90)),(.8,(93,54)),(1.3,(93,58)),(1.8,(93,53)),(2.3,(93,58)),(2.8,(93,53)),(5.8,(93,55)),(6.8,(82,90)),(8,(82,90))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); el(s,TEN,TENK,5.4); s.cizgi([(0,-3),(-.5,-10)],TENK,5.4); s.cizgi([(0,-2),(-.5,-10)],TEN,3.8)
for y in (-1.6,1,3.6): s.cizgi([(2,y),(5,y)],TENK,.9)
s.kapa(); takip(s,'El',K)
for i,(x,y,t) in enumerate(((104,40,.9),(84,42,1.5),(106,58,2.3))): yildiz(s,f'Y{i}',x,y,5.5,[t,t+2.2,t+4.2])

# ---- TESHIS: 1 buyutecle arar, 2 rontgende gorur, 3 raporu tamamlar. Aranan sey bilgisayardaki bocek.
def bocek(s,ad,x,y,o=1):   # merkezi (x,y); bacaklari kipirdar
    s.ac(ad,mer=(x,y)); s+=f'<Canvas><Canvas.RenderTransform><TransformGroup><ScaleTransform ScaleX="{o}" ScaleY="{o}"/><TranslateTransform X="{x}" Y="{y}"/></TransformGroup></Canvas.RenderTransform>'
    s.ac(ad+'Bc',mer=(0,0))
    for i in (-3.4,0,3.4): s.cizgi([(i*1.35,-7),(i,0),(i*1.35,7)],'#5E1715',1.3)
    s.kapa(); s.an(ad+'BcOlc','ScaleX',[(0,1),(.15,.72),(.3,1)],.3)
    s.cizgi([(6,-1),(10,-4)],'#5E1715',1.1); s.cizgi([(6,1),(10,4)],'#5E1715',1.1); s.daire(6,0,2.8,'#33383D'); s.daire(0,0,6,'#E0453F',ry=4.7); s.cizgi([(-5.6,0),(4,0)],'#5E1715',1.1)
    for a,c in ((-2.6,-2.3),(1.4,-2.3),(-2.6,2.3),(1.4,2.3)): s.daire(a,c,1,'#5E1715')
    s.kapa(); s.kapa()
def buyutec(s):   # el (0,0) noktasinda, camin merkezi (27,-17)
    s.cizgi([(-3,2),(16,-10)],'#23272B',6.4); s.cizgi([(-3,2),(16,-10)],TUN,4.2); s.daire(27,-17,14,'#23272B'); s.daire(27,-17,12.8,CEL); s.daire(27,-17,10.4,'#BFF6FF','Opacity="0.34"'); s.yol('M20,-19 A8,8 0 0 1 27,-25',ek='Stroke="#E8FFFFFF" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"')
def ekran(s):   # yuzsuz ekran: duz yazi satirlari
    s.kutu(112,102,80,6,CELK,2); s.cizgi([(122,108),(122,136)],CELK,4.5); s.cizgi([(182,108),(182,136)],CELK,4.5); s.kutu(146,90,12,10,CEL); s.kutu(136,98,32,4.5,CEL,2); s.kutu(113,38,78,54,CEL,5); s.kutu(117,42,70,46,'#0F3A41',2.5)
    for y,e in ((49,40),(56,54),(63,34),(70,48),(77,58),(83,28)): s.cizgi([(122,y),(122+e,y)],'#1F6B73',2)

s=Sahne('STeshis1',8); zemin(s); ekran(s)
bocek(s,'Bo',150,66,.8); s.an('BoKay','X',[(0,24),(1.8,24),(2.5,-20),(4.3,-20),(5,20),(8,24)]); s.an('BoKay','Y',[(0,10),(1.8,10),(2.5,12),(4.3,12),(5,-14),(6.6,-14),(7.4,10),(8,10)]); s.an('BoDon','Angle',[(0,180),(2.6,180),(2.8,0),(4.3,0),(4.6,-38),(5.2,0),(6.6,60),(7.4,180),(8,180)])
doktor(s,[(0,2),(1.4,-3),(2.6,6),(3.8,5),(5,-4),(6.4,3),(8,2)],[(0,1),(2.9,1),(3,.1),(3.1,1),(5.6,1),(5.7,.1),(5.8,1),(8,1)]); boru(s)
K=yumusak([(0,(96,92)),(1.6,(107,74)),(2.6,(107,74)),(3.8,(98,93)),(4.6,(98,93)),(5.6,(109,84)),(6.6,(109,84)),(8,(96,92))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); buyutec(s); el(s,TEN,TENK); s.kapa(); takip(s,'El',K)
for i,(x,y,t) in enumerate(((80,24,1),(92,16,3.2),(82,20,5.4))):
    ad=f'So{i}'; s.ac(ad,mer=(x,y)); s.yol(f'M{x-3.6},{y-3} Q{x-3},{y-8} {x+.6},{y-7.6} Q{x+4.6},{y-6.6} {x+3.6},{y-2.8} Q{x+2.6},{y-.8} {x},{y+.6} L{x},{y+2.6}',ek=f'Stroke="{TUN}" StrokeThickness="2.6" StrokeStartLineCap="Round" StrokeEndLineCap="Round"'); s.daire(x,y+6.6,1.6,TUN); s.kapa()
    gorun(s,ad,[(0,0),(t,0),(t+.2,1),(t+1.2,1),(t+1.6,0),(8,0)]); s.an(ad+'Kay','Y',[(0,4),(t,4),(t+1.6,-5),(8,-5)])

s=Sahne('STeshis2',8); zemin(s)
s.cizgi([(152,96),(152,132)],CELK,5); s.cizgi([(136,136),(168,136)],CELK,5); s.kutu(108,26,88,72,CELK,5); s.kutu(112,30,80,64,'#0B2A33',3)
for x,y,e,b in ((118,36,22,16),(146,36,16,10),(168,36,18,26),(118,60,14,26),(166,70,20,18)): s.kutu(x,y,e,b,'#1D5966',2); s.kutu(x+2.5,y+2.5,e-5,b-5,'#2F8496',1)
s.yol('M140,44 H146 M129,52 V60 M132,72 H142 M162,41 H168 M177,62 V70 M150,86 V90 H132 V86',ek='Stroke="#2F8496" StrokeThickness="1.6"')
bocek(s,'Bo',149,68,1.15); gorun(s,'Bo',[(0,0),(1.95,0),(2.25,1),(7.6,1),(8,0)])
s.ac('Isn'); s.kutu(112,30,80,3,'#7FF3FF',1); s.kutu(112,22,80,8,'#7FF3FF',0,'Opacity="0.16"'); s.kapa(); s.an('IsnKay','Y',[(0,0),(3.2,61),(8,61)],yum=False); gorun(s,'Isn',[(0,0),(.1,1),(3.1,1),(3.3,0),(8,0)])
s.ac('Hed',mer=(149,68)); s.yol('M136,61 V55 H142 M156,55 H162 V61 M162,75 V81 H156 M142,81 H136 V75',ek=f'Stroke="{TUN}" StrokeThickness="2.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"'); s.kapa()
gorun(s,'Hed',[(0,0),(3.5,0),(3.8,1),(7.6,1),(8,0)])
for o in ('ScaleX','ScaleY'): s.an('HedOlc',o,[(0,1.7),(3.5,1.7),(4.1,1),(4.7,1.1),(5.3,1),(5.9,1.1),(6.5,1),(8,1)])
doktor(s,[(0,-2),(1.6,2),(3.2,6),(4,-5),(5,3),(6.4,3),(8,-2)],[(0,1),(3.6,1),(3.7,.1),(3.8,1),(6,1),(6.1,.1),(6.2,1),(8,1)]); boru(s)
K=yumusak([(0,(84,92)),(3.3,(84,92)),(4.1,(100,76)),(4.7,(98,77)),(5.3,(100,76)),(5.9,(98,77)),(6.8,(100,76)),(7.7,(84,92)),(8,(84,92))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); s.cizgi([(-4,1),(33,-8)],'#23272B',3.2); s.cizgi([(-4,1),(33,-8)],BEY,1.8); s.daire(33,-8,2,KIR); el(s,TEN,TENK); s.kapa(); takip(s,'El',K)
s.ac('Unl',mer=(84,18)); s.cizgi([(84,8),(84,18)],KIR,4); s.daire(84,25,2.4,KIR); s.kapa()
for o in ('ScaleX','ScaleY'): s.an('UnlOlc',o,[(0,0),(3.7,0),(3.95,1.3),(4.15,1),(6.6,1),(6.9,0),(8,0)])

s=Sahne('STeshis3',8); zemin(s)
s.cizgi([(152,112),(152,132)],CELK,5); s.cizgi([(136,136),(168,136)],CELK,5); s.kutu(118,22,68,92,'#7A5533',4); s.kutu(123,30,58,79,BEY,2); s.kutu(141,17,22,9,CEL,2.5); s.daire(152,19,2.4,CELK)
for i,(y,e) in enumerate(((42,26),(56,22),(70,28))):
    s.kutu(128,y-4,8,8,'#C9D0D5',1.5); s.cizgi([(142,y),(142+e,y)],'#AEB7BE',2.6); ad=f'Tk{i}'; t=.9+i*1.1
    s+=f'<Polyline x:Name="{ad}" Points="129,{y} 131.5,{y+3} 137.5,{y-5}" Stroke="#3F9A4A" StrokeThickness="2.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round" StrokeLineJoin="Round" StrokeDashArray="6 20" StrokeDashOffset="6"/>'; s.an(ad,'StrokeDashOffset',[(0,6),(t,6),(t+.35,0),(8,0)],yum=False); gorun(s,ad,[(0,0),(t,0),(t+.05,1),(7.7,1),(8,0)])
s.kutu(127,80,50,24,'#F6DCD8',3); bocek(s,'Bo',143,92,1.1); s.ac('Dai',mer=(143,92)); s.yol('M143,80.5 A14,11.5 0 1 1 142.9,80.5 Z',ek=f'Stroke="{KIR}" StrokeThickness="2.4"'); s.kapa(); s.cizgi([(162,88),(172,88)],'#D9A29C',2.4); s.cizgi([(162,95),(170,95)],'#D9A29C',2.4)
for o in ('ScaleX','ScaleY'): s.an('DaiOlc',o,[(0,0),(4.4,0),(4.75,1.2),(5,1),(7.6,1),(7.9,0),(8,0)])
doktor(s,[(0,2),(.9,-3),(2,0),(3.2,4),(4.6,7),(5.4,-8),(6.8,-6),(8,2)],[(0,1),(2.4,1),(2.5,.1),(2.6,1),(5.2,1),(5.3,.1),(5.4,1),(8,1)]); boru(s)
K=yumusak([(0,(88,88)),(.8,(104,54)),(1.2,(107,52)),(1.9,(104,63)),(2.3,(107,60)),(3,(104,75)),(3.4,(107,72)),(4.3,(106,88)),(4.8,(108,84)),(5.6,(94,56)),(7,(94,56)),(8,(88,88))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); s.cizgi([(-4,3),(16,-6)],'#23272B',4.4); s.cizgi([(-4,3),(13,-4.6)],TUR,2.8); el(s,TEN,TENK); s.kapa(); takip(s,'El',K)
s+=hale(88,18,20,isik(255,214,102,190),'AmpH'); s.ac('Amp',mer=(88,18)); s.yol('M88,8 A8.5,8.5 0 0 1 92.5,23 V26 H83.5 V23 A8.5,8.5 0 0 1 88,8 Z','#FFD166','Stroke="#C99A2E" StrokeThickness="1.2"'); s.kutu(84,26.5,8,4,CEL,1); s.kapa()
gorun(s,'AmpH',[(0,0),(5.3,0),(5.6,1),(6,.55),(6.4,1),(7.5,1),(7.8,0),(8,0)])
for o in ('ScaleX','ScaleY'): s.an('AmpOlc',o,[(0,0),(5.2,0),(5.5,1.25),(5.7,1),(7.5,1),(7.8,0),(8,0)])

# ---- BAKIM: kaynakci. 6,2 sn kaynak yapar, sonra maskesini kaldirip bakar.
b=Sahne('SBakim1',9); zemin(b)
b.kutu(6,104,30,30,KIR,4); b.kutu(6,104,30,8,'#9E2E2C',4); b.daire(14,121,4.5,BEY); b.cizgi([(14,121),(16.5,118.5)],KOY,1.4); b.kutu(23,117,8,3,TUN,1.5); b.kutu(23,123,8,3,TUR,1.5); b.daire(12,136,3.4,KOY); b.daire(30,136,3.4,KOY)
b.yol('M34,126 C52,146 70,142 84,120 S104,112 110,96',ek=f'Stroke="#15171A" StrokeThickness="3.4"'); b.yol('M34,126 C52,146 70,142 84,120 S104,112 110,96',ek=f'Stroke="#5A6169" StrokeThickness="1.4"')
# is parcasi: ayakli tezgahta iki celik levha
b.cizgi([(128,120),(122,137)],CELK,5); b.cizgi([(180,120),(186,137)],CELK,5); b.kutu(112,113,84,8,CELK,2); b.kutu(116,105,38,8,CEL,1.5); b.kutu(155,105,37,8,'#8D969F',1.5)
b+='<Line X1="154.5" Y1="105" X2="154.5" Y2="113" Stroke="#F2A23C" StrokeThickness="2.4"/>'
# isci: diz cokmus
b.cizgi([(60,102),(63,131),(40,134)],TURK,14); b.cizgi([(38,134),(34,134)],'#7A5533',11)
b.cizgi([(62,101),(94,102),(94,128)],TUR,14); b.cizgi([(95,134),(103,135)],'#7A5533',10)
b.cizgi([(62,100),(74,68)],TUR,25); b.cizgi([(70,101),(81,74)],TUNK,13); b.cizgi([(71,99),(81,75)],TUN,10); b.cizgi([(72,66),(80,76)],TUNK,3)
b.kutu(76,53,9,10,TENK,3)
yuz(b,84,44,'BGoz'); b.yol('M70,45 A14.5,14.5 0 0 1 97,38 L70,45 Z',TUN); b.yol('M70,45 A14.5,14.5 0 0 1 80,30',ek=f'Stroke="{TUNK}" StrokeThickness="2"')
b.ac('BMaske',mer=(79,37)); b.yol('M78,30 L95,30 Q102,32 102,42 L100,56 Q98,62 90,62 L82,58 L77,46 Z',CELK); b.yol('M81,33 L94,33 Q99,35 99,42 L98,46 L82,46 Z','#5F6770'); b.kutu(88,37,11,7,'#0E2D33',1.5); b.kutu(88,37,11,7,'#BFF6FF',1.5,'x:Name="BCam" Opacity="0"'); b.daire(79,37,3,CEL); b.kapa()
b+=hale(100,70,52,isik(150,225,255,70),'BAydin')
b.ac('BKol')
b.cizgi([(130,83),(143,95),(151,103)],'#9AA3AC',4); b.cizgi([(122,84),(131,84)],'#6B747D',7)
b.cizgi([(74,71),(96,92),(119,86)],TURK,12); b.cizgi([(74,71),(96,92),(119,86)],TUR,9.5); b.cizgi([(112,88),(121,85)],TUNK,12); b.cizgi([(113,88),(122,85)],TUN,9.5)
b+=hale(153,104,34,isik(120,215,255,210),'BHale'); b+=hale(153,104,11,isik(255,255,255,255),'BParla')
b.kapa()
b.ac('BKiv')
for i in range(20):
    ac=random.uniform(-165,-15)*math.pi/180; h=random.uniform(16,40); dx=math.cos(ac)*h*1.25; tep=math.sin(ac)*h*.8-4; sure=random.choice([.6,.75,.9,1.0]); r=random.choice([1.1,1.4,1.8]); ad=f'K{i}'; bas=random.uniform(0,.9)
    b+=f'<Ellipse x:Name="{ad}" Canvas.Left="{f(153-r)}" Canvas.Top="{f(103-r)}" Width="{f(2*r)}" Height="{f(2*r)}" Fill="{random.choice(["#FFF3C4","#FFD166","#FF9F1C","#FFFFFF"])}" Opacity="0"><Ellipse.RenderTransform><TranslateTransform x:Name="{ad}Kay"/></Ellipse.RenderTransform></Ellipse>'
    b.an(ad+'Kay','X',[(0,0),(sure,dx)],sure,bas,False)
    b.an(ad+'Kay','Y',[(k/6*sure,tep*4*(k/6)*(1-k/6)+30*(k/6)**2) for k in range(7)],sure,bas,False)
    b.an(ad,'Opacity',[(0,1),(sure*.6,1),(sure,0)],sure,bas,False)
b.kapa()
for i in range(3):
    ad=f'Dum{i}'; b+=f'<Ellipse x:Name="{ad}" Canvas.Left="146" Canvas.Top="88" Width="14" Height="12" Fill="#9AA3AC" Opacity="0"><Ellipse.RenderTransform><TranslateTransform x:Name="{ad}Kay"/></Ellipse.RenderTransform></Ellipse>'
    b.an(ad+'Kay','Y',[(0,0),(3,-62)],3,i,False); b.an(ad+'Kay','X',[(0,0),(1.5,7+i*2),(3,2)],3,i); b.an(ad,'Opacity',[(0,0),(.6,.2),(3,0)],3,i,False)
tit=[]; t=0
while t<6.1: tit.append((t,random.choice([1,.55,.9,.7,1,.45]))); t+=.09
yan=tit+[(6.2,0),(8.55,0),(8.6,1),(9,.8)]
for ad,k in (('BHale',1),('BParla',1),('BAydin',1),('BCam',.85)): b.an(ad,'Opacity',[(t,v*k) for t,v in yan],yum=False)
b.an('BKiv','Opacity',[(0,1),(6.1,1),(6.4,0),(8.5,0),(8.7,1),(9,1)],yum=False)
b.an('BKolKay','X',[(0,0),(1.5,1.6),(3,-1),(4.6,1.6),(6.2,0),(6.6,-5),(8.2,-5),(8.55,0),(9,0)]); b.an('BKolKay','Y',[(0,0),(6.2,0),(6.6,4),(8.2,4),(8.55,0),(9,0)])
b.an('BKivKay','X',[(0,0),(1.5,1.6),(3,-1),(4.6,1.6),(6.2,0),(9,0)])
b.an('BMaskeDon','Angle',[(0,0),(6.4,0),(6.85,-100),(8.1,-100),(8.5,0),(9,0)]); b.an('BGozOlc','ScaleY',[(0,1),(7.2,1),(7.28,.1),(7.36,1),(7.6,1),(7.68,.1),(7.76,1),(9,1)],yum=False)


# ---- BAKIM 2 ve 3: kaynatilan levha kasaya vidalanir, sonra kasa silinip parlatilir.
def tezgah(s): s.cizgi([(122,120),(116,137)],CELK,5); s.cizgi([(180,120),(186,137)],CELK,5); s.kutu(106,113,90,8,CELK,2)
def kasa(s,isik):
    s.kutu(124,42,58,71,'#23272B',4); s.kutu(126,44,54,67,'#5F6A74',3); s.kutu(130,48,30,59,'#8D969F',2); s.kutu(144.2,48,1.8,59,'#F2A23C'); s.kutu(164,48,12,3.4,KOY,1.5); s.kutu(164,54,12,3.4,KOY,1.5)
    for y in (88,93,98,103): s.kutu(164,y,12,2,KOY,1)
    s.daire(170,72,5.4,KOY); s.daire(170,72,3.6,'#3A4148'); s+=f'<Ellipse x:Name="Led" Canvas.Left="166.4" Canvas.Top="68.4" Width="7.2" Height="7.2" Fill="#4FE0A0" Opacity="0"/>'; gorun(s,'Led',isik)
def usta(s,bas,goz,arka=True):
    if arka: s.cizgi([(49,72),(41,90),(46,103)],TURK,11); s.daire(47,105,5.2,TUNK)
    bacak(s,57,TUR,TURK,'#7A5533')
    s.cizgi([(56,101),(57,74)],TUR,25); s.yol('M53,70 L67,70 L70.5,112 L50,112 Z',TUN,f'Stroke="{TUNK}" StrokeThickness="1.4" StrokeLineJoin="Round"'); s.cizgi([(54,71),(50,63)],TUNK,3); s.kutu(55,90,11,9,TUNK,1.5)
    s.ac('Bas',mer=(58,56)); s.kutu(53,52,9,11,TENK,3); yuz(s,58,42,'Goz'); s.yol('M43.5,42 A14.5,14.5 0 0 1 71,36 L43.5,42 Z',TUN); s.cizgi([(44,42),(71,36)],TUNK,2.2)
    s+='<Canvas><Canvas.RenderTransform><TransformGroup><TranslateTransform X="-26" Y="-6.5"/><RotateTransform Angle="-100" CenterX="53" CenterY="33"/></TransformGroup></Canvas.RenderTransform>'; s.yol('M78,30 L95,30 Q102,32 102,42 L100,56 Q98,62 90,62 L82,58 L77,46 Z',CELK); s.yol('M81,33 L94,33 Q99,35 99,42 L98,46 L82,46 Z','#5F6770'); s.kutu(88,37,11,7,'#0E2D33',1.5); s.daire(79,37,3,CEL); s.kapa(); s.kapa()
    s.an('BasDon','Angle',bas); s.an('GozOlc','ScaleY',goz,yum=False)
def vida(s,x,y): s.daire(x,y,3.6,'#23272B'); s.yol('M'+' L'.join(f'{f(x+2.8*math.cos(i*math.pi/3))},{f(y+2.8*math.sin(i*math.pi/3))}' for i in range(6))+' Z','#D5DBE0')
KU=dict(renk=TUR,kenar=TURK,kal=10,omuz=TUR); OU=(62,72)
s=Sahne('SBakim2',7.5); zemin(s); tezgah(s); kasa(s,[(0,0),(7.5,0)]); usta(s,[(0,3),(1,-2),(2,4),(3,-2),(4,4),(5,-2),(6,-5),(7.5,3)],[(0,1),(6,1),(6.1,.1),(6.2,1),(7.5,1)])
for x,y in ((135,53),(155,53),(155,102)): vida(s,x,y)
CV=(135,80); LA=36; ang=[]
for i in range(3): t=.3+i*1.8; ang+=[(t,24),(t+1,-26),(t+1.7,24)]
ang=[(0,24)]+ang+[(7.5,24)]; G=[]
for (t0,a0),(t1,a1) in zip(ang,ang[1:]):
    n=1 if a0==a1 else 8
    for i in range(n): q=i/n; G.append((t0+(t1-t0)*q,a0+(a1-a0)*q*q*(3-2*q)))
G.append((7.5,24)); uc=lambda a:(CV[0]-LA*math.cos(math.radians(-a)),CV[1]-LA*math.sin(math.radians(-a)))
s.ac('Vd',mer=CV); vida(s,*CV); s.kapa(); dn=[(0,0)]; top=0
for (t0,a0),(t1,a1) in zip(G,G[1:]):
    if a1<a0: top+=a0-a1
    dn.append((t1,top))
s.an('VdDon','Angle',dn,yum=False)
s.ac('An',mer=CV); s.cizgi([(CV[0]-7,CV[1]),(CV[0]-LA,CV[1])],'#23272B',7.5); s.cizgi([(CV[0]-7,CV[1]),(CV[0]-LA,CV[1])],'#B9C1C8',5); s.yol(f'M{CV[0]-9},{CV[1]-6.5} L{CV[0]+4},{CV[1]-7} L{CV[0]+4},{CV[1]-3.4} L{CV[0]-3},{CV[1]-3.4} L{CV[0]-3},{CV[1]+3.4} L{CV[0]+4},{CV[1]+3.4} L{CV[0]+4},{CV[1]+7} L{CV[0]-9},{CV[1]+6.5} Z','#B9C1C8','Stroke="#23272B" StrokeThickness="1.2" StrokeLineJoin="Round"'); s.kapa()
s.an('AnDon','Angle',[(t,-a) for t,a in G],yum=False)
K=[(t,uc(a)) for t,a in G]; K=[(t,(CV[0]-LA*math.cos(math.radians(a)),CV[1]+LA*math.sin(math.radians(a)))) for t,a in G]
kol(s,'Kl',OU,K,**KU); s.ac('El'); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K); yildiz(s,'Y0',135,80,9,[5.7,6.4])

s=Sahne('SBakim3',8); zemin(s); tezgah(s); kasa(s,[(0,0),(5.4,0),(5.6,1),(5.8,.2),(6,1),(8,1)]); 
for x,y in ((135,53),(155,53),(155,102),(135,80)): vida(s,x,y)
for i,(x,y,r,t) in enumerate(((133,66,6,1.2),(150,70,7.5,2.2),(140,94,7,3.2),(166,82,6,4),(172,60,5,4.6),(152,56,4.5,1.7))): s+=f'<Ellipse x:Name="Kir{i}" Canvas.Left="{f(x-r)}" Canvas.Top="{f(y-r*.75)}" Width="{f(2*r)}" Height="{f(1.5*r)}" Fill="#5B4636" Opacity="0.75"/>'; gorun(s,f'Kir{i}',[(0,.75),(t,.75),(t+.7,0),(7.9,0),(8,.0)])
usta(s,[(0,2),(.8,5),(1.6,0),(2.4,5),(3.2,0),(4,5),(5,0),(5.8,-6),(7,-4),(8,2)],[(0,1),(5.8,1),(5.9,.1),(6,1),(6.6,1),(6.7,.1),(6.8,1),(8,1)])
s.yol('M88,120 L106,120 L103.5,138 L90.5,138 Z',KIR); s.daire(97,120,9,'#9E2E2C',ry=2.6); s.daire(97,120,7.4,'#BFE9F2',ry=1.7)
for i,(x,y,r) in enumerate(((92,116,3),(97,114.5,3.8),(102,116.5,2.8))): s.daire(x,y,r,'#DDF3F8','Opacity="0.9"')
K=[]
for i in range(49): q=i/48; a=q*2*math.pi*5; K.append((.5+4.3*q,(107+5*math.cos(a),76+9*math.sin(a)+7*math.sin(q*2*math.pi))))
K=yumusak([(0,(84,92)),K[0]])+K[1:]; K+=yumusak([K[-1],(5.6,(84,92)),(8,(84,92))])[1:]
kol(s,'Kl',OU,K,**{**KU,'L1':27,'L2':27}); s.ac('Bz'); s.yol('M2,-8 Q16,-12 22,-6 Q26,2 22,9 Q12,13 4,8 Z','#F6DFA6','Stroke="#C9A85C" StrokeThickness="1.4" StrokeLineJoin="Round"'); s.yol('M8,-6 Q12,0 8,6 M15,-7 Q18,0 15,7',ek='Stroke="#C9A85C" StrokeThickness="1.2"'); el(s,TUN,TUNK); s.kapa(); takip(s,'Bz',K)
for i,(x,y,r,t) in enumerate(((130,48,8,5.2),(176,50,7,5.6),(150,76,9,6),(178,100,6,6.3),(132,104,6,5.8))): yildiz(s,f'Y{i}',x,y,r,[t,t+1.1],'#FFFFFF')

# ---- SISTEM: 1 carklari elle cevirir, 2 yaglar ve carklar hizlanir, 3 carklar kendi donerken kahve icer.
def cark(x,y,ri,rd,n,faz=0):
    p=[]; a=2*math.pi/n
    for i in range(n):
        for o,r in ((-.29,ri),(-.17,rd),(.17,rd),(.29,ri)): p.append((x+r*math.cos((i+o)*a+faz),y+r*math.sin((i+o)*a+faz)))
    return 'M'+' L'.join(f'{f(u)},{f(v)}' for u,v in p)+' Z'
C1=(127,86); n1,n2,n3=16,10,8; m=2.2; R1,R2,R3=m*n1,m*n2,m*n3
yon=math.radians(-58); C2=(C1[0]+(R1+R2)*math.cos(yon),C1[1]+(R1+R2)*math.sin(yon)); yon3=math.radians(27); C3=(C1[0]+(R1+R3)*math.cos(yon3),C1[1]+(R1+R3)*math.sin(yon3))
def esle(n,nb,yonu): return yonu+math.pi+((yonu*nb/(2*math.pi))%1+.5)*2*math.pi/n   # dis, karsi carkin araligina denk gelir
def carklar(s,aci):   # aci: buyuk carkin (sn, derece) cizelgesi; digerleri dis oraninda ters doner
    s.cizgi([C1,(C1[0],134)],CELK,9); s.cizgi([(C1[0]-20,136),(C1[0]+20,136)],CELK,6); s.cizgi([C1,C2],CELK,7); s.cizgi([C1,C3],CELK,6)
    for ad,c,R,n,renk,koyu,faz in (('C2',C2,R2,n2,TUN,TUNK,esle(n2,n1,yon)),('C3',C3,R3,n3,KIR,'#8E2927',esle(n3,n1,yon3)),('C1',C1,R1,n1,TUR,TURK,0)):
        s.ac(ad,mer=(f(c[0]),f(c[1]))); d=cark(c[0],c[1],R-3,R+2.6,n,faz); s.yol(d,koyu,f'Stroke="{koyu}" StrokeThickness="2.4" StrokeLineJoin="Round"'); s.yol(d,renk); s.daire(c[0],c[1],R*.68,koyu); s.daire(c[0],c[1],R*.6,renk)
        for i in range(5): a=i*2*math.pi/5+.3; s.daire(c[0]+R*.42*math.cos(a),c[1]+R*.42*math.sin(a),R*.13,'#232528')
        s.kapa(); s.an(ad+'Don','Angle',[(t,a*(1 if n==n1 else -n1/n)) for t,a in aci],yum=False)
def gobek(s): s.daire(*C1,12,'#23272B'); s.daire(*C1,10.5,'#A9B2BA'); s.yol('M'+' L'.join(f'{f(C1[0]+6*math.cos(i*math.pi/3))},{f(C1[1]+6*math.sin(i*math.pi/3))}' for i in range(6))+' Z',CELK)
def teknisyen(s,bas,goz,arka=None):
    if arka: s.cizgi(arka,'#B9C1C8',11); s.cizgi(arka,'#D3D9DD',9); s.daire(*arka[-1],5,TUNK)
    s.cizgi([(42,100),(38,130)],TUNK,13); s.cizgi([(52,100),(58,130)],TUN,13); s.cizgi([(37,135),(46,135)],'#4A3A2C',8); s.cizgi([(57,135),(67,135)],'#4A3A2C',8)
    s.cizgi([(47,102),(50,68)],BEY,24); s.cizgi([(47,104),(48,86)],TUN,23); s.cizgi([(43,88),(42,64)],TUN,4); s.cizgi([(56,88),(57,64)],TUN,4); s.kutu(42,90,12,8,TUNK,1.5)
    s.ac('Bas',mer=(52,54)); s.kutu(47,50,9,11,TENK,3); yuz(s,53,40,'Goz'); s.yol('M38.5,39 A14.5,14.5 0 0 1 66,33 L73,34.5 Q74,37.5 70,37.5 L40,39.5 Z',TUR); s.cizgi([(41,38.5),(66,36.5)],TURK,2.4); s.kapa(); s.an('BasDon','Angle',bas); s.an('GozOlc','ScaleY',goz,yum=False)
KT=dict(renk=BEY,kenar='#B9C1C8',kal=9.5,L1=26,L2=26,omuz=BEY); OT=(53,70)

s=Sahne('SSistem1',7.2); zemin(s); G=[]; D=[(0,0)]; A0,A1=24,-21; r=56
for v in range(3):
    b0=v*2.4
    for i in range(11): q=i/10; G.append((b0+.15+1.15*q,A0+(A1-A0)*q*q*(3-2*q))); D.append((G[-1][0],45*v+A0-G[-1][1]))
    for i in range(1,11): q=i/10; G.append((b0+1.45+.75*q,A1+(A0-A1)*q*q*(3-2*q)))
G=[(0,A0)]+G+[(7.2,A0)]; D.append((7.2,135)); carklar(s,D)
teknisyen(s,[(b+t,a) for b in (0,2.4,4.8) for t,a in ((0.01,4),(1.3,-6))]+[(7.2,4)],[(0,1),(1.9,1),(2,.1),(2.1,1),(5.6,1),(5.7,.1),(5.8,1),(7.2,1)])
s.ac('An',mer=C1); s.cizgi([C1,(C1[0]-r+2,C1[1])],'#23272B',9.5); s.cizgi([C1,(C1[0]-r+2,C1[1])],'#A9B2BA',6.5); gobek(s); s.kapa(); s.an('AnDon','Angle',[(t,-a) for t,a in G],yum=False)
K=[(t,(C1[0]-r*math.cos(math.radians(a)),C1[1]+r*math.sin(math.radians(a)))) for t,a in G]
kol(s,'Kl',OT,K,**KT); s.ac('El'); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K)

s=Sahne('SSistem2',8); zemin(s)
D=[(0,0),(.6,3),(.9,3),(1.4,7),(1.7,7),(2.3,12),(2.6,12),(3.2,18),(3.6,22),(4.2,34),(4.8,54),(5.4,80),(6,110),(8,225)]; carklar(s,D); gobek(s)
teknisyen(s,[(0,0),(1.2,6),(3.6,6),(4.6,-4),(6,3),(8,0)],[(0,1),(4.6,1),(4.7,.1),(4.8,1),(6.5,1),(6.6,.1),(6.7,1),(8,1)],[(44,72),(35,88),(41,102)])
K=yumusak([(0,(80,86)),(1.1,(86,50)),(3.6,(86,50)),(4.8,(80,88)),(8,(80,88))]); EG=[(0,-8),(1.1,-8),(1.5,16),(3.4,16),(3.8,-8),(8,-8)]
s.ac('Yag',mer=(0,0)); s.yol('M9,-4 Q22,-13 33,-9',ek='Stroke="#23272B" StrokeThickness="4.6" StrokeEndLineCap="Round"'); s.yol('M9,-4 Q22,-13 33,-9',ek='Stroke="#C7CED4" StrokeThickness="2.6" StrokeEndLineCap="Round"'); s.yol('M-7,-3 L11,-3 L13,12 L-9,12 Z',KIR,'Stroke="#8E2927" StrokeThickness="1.4" StrokeLineJoin="Round"'); s.kutu(-3,-7.5,10,5,'#8E2927',1.5); s.daire(2,5,4,'#F2C14E'); s.kapa(); takip(s,'Yag',K,(3,0)); s.an('YagDon','Angle',EG)
for i in range(4):
    ad=f'Dm{i}'; t=1.6+i*.5; s.ac(ad); s.yol('M121.5,48 Q124.8,53.5 121.5,55.4 Q118.2,53.5 121.5,48 Z','#F2C14E'); s.kapa(); s.an(ad,'Opacity',[(0,0),(t,0),(t+.05,1),(t+.38,1),(t+.42,0),(8,0)],yum=False); s.an(ad+'Kay','Y',[(0,0),(t,0),(t+.4,-1.5),(8,-1.5)],yum=False)
kol(s,'Kl',OT,K,**KT); s.ac('El'); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K)
for i,(x,y,t) in enumerate(((104,56,5),(176,62,5.5),(150,120,6),(184,22,6.4))): yildiz(s,f'Y{i}',x,y,6,[t,t+1])

s=Sahne('SSistem3',8); zemin(s); carklar(s,[(0,0),(8,360)]); gobek(s)
teknisyen(s,[(0,0),(1.4,-3),(2,-12),(3.4,-12),(4.2,0),(5.5,4),(6.5,-3),(8,0)],[(0,1),(1.8,1),(1.95,.12),(3.5,.12),(3.7,1),(6,1),(6.1,.1),(6.2,1),(8,1)],[(44,72),(34,86),(43,98)])
K=yumusak([(0,(72,82)),(1,(72,82)),(1.9,(68,57)),(3.4,(68,56)),(4.4,(72,82)),(8,(72,82))])
s.ac('Kp',mer=(0,0)); s.yol('M5,-6 Q-4,-6 -3,0 Q-2,5 5,4',ek=f'Stroke="{TURK}" StrokeThickness="2.6"'); s.kutu(4,-9,14,16,TUR,2.5); s.kutu(4,-9,14,3,'#5B3A24',1.2); s.kutu(7.5,-2.5,7,4,BEY,1); s.kapa(); takip(s,'Kp',K); s.an('KpDon','Angle',[(0,0),(1.7,0),(2.2,-26),(3.3,-26),(3.8,0),(8,0)])
kol(s,'Kl',OT,K,**KT); s.ac('El'); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K)
for i in range(2):
    ad=f'Bu{i}'; s.ac(ad); s.yol(f'M{80+i*5},68 q3,-4 0,-8 q-3,-4 0,-8',ek='Stroke="#C7CED4" StrokeThickness="1.8" StrokeStartLineCap="Round" StrokeEndLineCap="Round"'); s.kapa(); s.an(ad+'Kay','Y',[(0,3),(2,-7)],2,i*.6,False)
    gorun(s,ad,[(0,.6),(1,.6),(1.4,0),(4.4,0),(5,.6),(8,.6)])
for i,(x,y,t) in enumerate(((108,50,.6),(182,58,2.2),(146,122,3.8),(186,22,5.4))): yildiz(s,f'Y{i}',x,y,5.5,[t,t+1.6])

# ---- EK SAHNELER (29 Aralik 2026): her menuye iki hikaye daha, bir de tiklayinca el sallayan uc isci.
def ucan(s,ad,t0,t1,a,b,yuk,don=360):   # adli grubu a'dan b'ye yay cizerek ucurur; ucmazken gorunmez
    n=8; q=[i/n for i in range(n+1)]; T=[t0+(t1-t0)*i for i in q]
    X=[a[0]+(b[0]-a[0])*i for i in q]; Y=[a[1]+(b[1]-a[1])*i-4*yuk*i*(1-i) for i in q]
    s.an(ad+'Kay','X',[(0,X[0])]+list(zip(T,X))+[(s.sure,X[-1])],yum=False); s.an(ad+'Kay','Y',[(0,Y[0])]+list(zip(T,Y))+[(s.sure,Y[-1])],yum=False)
    s.an(ad+'Don','Angle',[(0,0),(t0,0),(t1,don),(s.sure,don)],yum=False); gorun(s,ad,[(0,0),(t0-.01,0),(t0,1),(t1,1),(t1+.05,0),(s.sure,0)])
def hortum(s,ad,A,K,ofs,renk,kal):   # A sabit uc, obur uc eli izler
    g=lambda p:(p[0]+ofs[0],p[1]+ofs[1]); x,y=g(K[0][1]); o=lambda p:((A[0]+p[0])/2-6,max(A[1],p[1])+10)
    for ek,r,k in (('a','#15171A',kal+1.8),('b',renk,kal)):
        s+=f'<Path Stroke="{r}" StrokeThickness="{f(k)}" StrokeStartLineCap="Round"><Path.Data><PathGeometry><PathFigure StartPoint="{f(A[0])},{f(A[1])}"><QuadraticBezierSegment x:Name="{ad}{ek}" Point1="{f(o((x,y))[0])},{f(o((x,y))[1])}" Point2="{f(x)},{f(y)}"/></PathFigure></PathGeometry></Path.Data></Path>'
        for oz,h in (('Point1',lambda p:o(g(p))),('Point2',g)):
            kk=''.join(f'<LinearPointKeyFrame KeyTime="0:0:{f(t)}" Value="{f(h(p)[0])},{f(h(p)[1])}"/>' for t,p in K)
            s.film.append(f'<PointAnimationUsingKeyFrames Storyboard.TargetName="{ad}{ek}" Storyboard.TargetProperty="{oz}" Duration="0:0:{f(s.sure)}" RepeatBehavior="Forever">{kk}</PointAnimationUsingKeyFrames>')

# SAGLIK 4: ilac atar, bilgisayar yutar ve iyilesir. 5: bilgisayar halter kaldirir, doktor sure tutar.
s=Sahne('SSaglik4',8); zemin(s); bilgisayar(s,[(0,1),(4.5,1),(5.2,0),(8,0)],[(0,0),(4.5,0),(5.2,1),(8,1)])
s.an('PcKay','Y',[(0,0),(2.4,0),(2.55,-4),(2.75,1),(2.9,0),(4.2,0),(4.35,-4),(4.55,1),(4.7,0),(5.4,0),(5.65,-7),(5.95,0),(6.15,-3),(6.35,0),(8,0)]); s.an('PcOlc','ScaleY',[(0,1),(2.4,1),(2.6,.95),(2.9,1),(4.2,1),(4.4,.95),(4.7,1),(8,1)])
doktor(s,[(0,0),(1.3,-5),(1.9,6),(2.8,2),(3.2,-5),(3.7,6),(4.8,2),(5.8,-5),(7,3),(8,0)],[(0,1),(2.7,1),(2.8,.1),(2.9,1),(5.6,1),(5.7,.1),(5.8,1),(8,1)]); boru(s)
K=yumusak([(0,(84,88)),(.7,(84,88)),(1.3,(76,56)),(1.8,(103,58)),(2.4,(100,62)),(3.1,(76,56)),(3.6,(103,58)),(4.4,(100,62)),(5.4,(84,88)),(8,(84,88))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); s.kutu(0,-15,12,16,'#D9822B',2.5); s.kutu(0,-10,12,7,BEY); s.kutu(1,-18.5,10,4.5,BEY,1); s.yol('M6,-9.2 V-4 M3.4,-6.6 H8.6',ek=f'Stroke="{KIR}" StrokeThickness="1.6"'); el(s,TEN,TENK); s.kapa(); takip(s,'El',K)
for i,t in enumerate((1.75,3.55)): s.ac(f'Hp{i}',mer=(0,0)); s.kutu(-7,-3.4,14,6.8,BEY,3.4); s.kutu(-7,-3.4,8,6.8,KIR if i else TUR,3.4); s.kapa(); ucan(s,f'Hp{i}',t,t+.7,(110,46),(152,70),20)
for i,(x,y,t) in enumerate(((108,34,5.3),(196,42,5.6),(152,28,5.9))): yildiz(s,f'Y{i}',x,y,6,[t,t+1.1],'#8FE9D0')

s=Sahne('SSaglik5',8); zemin(s); bilgisayar(s,None,[(0,1),(8,1)])
ik=[(0,0),(.9,-15),(1.3,-15),(2,0),(2.9,-15),(3.3,-15),(4,0),(4.9,-15),(5.3,-15),(6,0),(6.9,-15),(7.3,-15),(8,0)]
s.an('PcOlc','ScaleY',[(t,.965 if v==0 else 1.02) for t,v in ik])
for ad,x in (('Ka',122),('Kb',182)): KK=[(t,(x,33+v)) for t,v in ik]; KK=yumusak(KK); kol(s,ad,(x,44),KK,CEL,CELK,kal=5,L1=15,L2=15,bk=-1 if x<150 else 1)
s.ac('Hal'); s.cizgi([(106,33),(198,33)],'#23272B',4.6); s.cizgi([(106,33),(198,33)],'#C7CED4',2.8)
for x,r in ((108,KIR),(196,KIR)): s.kutu(x-3,21,6,24,'#23272B',2.4); s.kutu(x-2,22,4,22,r,1.8)
for x,r in ((114.5,TUN),(189.5,TUN)): s.kutu(x-2.6,25,5.2,16,'#23272B',2); s.kutu(x-1.7,26,3.4,14,r,1.4)
for x in (122,182): s.daire(x,33,3.6,CELK)
s.kapa(); K=yumusak([(t,(0,v)) for t,v in ik]); takip(s,'Hal',K); ter(s,8)
doktor(s,[(b+t,a) for b in (0,2,4,6) for t,a in ((0.01,4),(1,-6))]+[(8,4)],[(0,1),(1.6,1),(1.7,.1),(1.8,1),(5.6,1),(5.7,.1),(5.8,1),(8,1)]); boru(s)
K=yumusak([(0,(88,78)),(1,(89,71)),(2,(88,78)),(3,(89,71)),(4,(88,78)),(5,(89,71)),(6,(88,78)),(7,(89,71)),(8,(88,78))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); s.kutu(-1.8,-22,3.6,5,CEL,1); s.daire(0,-9,10,'#23272B'); s.daire(0,-9,8.8,CEL); s.daire(0,-9,7,BEY); s.ac('Ib',mer=(0,-9)); s.cizgi([(0,-9),(0,-14.4)],KIR,1.6); s.kapa(); s.an('IbDon','Angle',[(0,0),(8,1440)],yum=False); s.daire(0,-9,1.2,KOY); s.daire(-1,3,4.8,TENK); s.daire(-1,3,4,TEN); s.kapa(); takip(s,'El',K)

# TESHIS 4: mikroskopta mikrobu bulur. 5: bocegi agla yakalar.
s=Sahne('STeshis4',8); zemin(s); s.cizgi([(98,120),(94,137)],CELK,5); s.cizgi([(180,120),(186,137)],CELK,5); s.kutu(88,113,104,8,CELK,2)
s.kutu(97,106,41,7,CEL,2.5); s.cizgi([(128,106),(128,103)],CEL,6); s.yol('M128,108 Q142,88 122,68',ek='Stroke="#23272B" StrokeThickness="9" StrokeEndLineCap="Round"'); s.yol('M128,108 Q142,88 122,68',ek=f'Stroke="{CEL}" StrokeThickness="6" StrokeEndLineCap="Round"')
s.kutu(100,95,28,4,CELK,1); s.kutu(106,92.4,16,2.6,'#8FE9D0',.8,'Opacity="0.9"')
s.ac('Tup'); s.cizgi([(86,53),(111,78)],'#23272B',12); s.cizgi([(86,53),(111,78)],BEY,9.4); s.cizgi([(82,49),(86,53)],'#23272B',9); s.cizgi([(98,65),(101,68)],TUR,10); s.kutu(108,78,8,8,'#23272B',1.5); s.kutu(109.6,85,4.8,5,CEL,1); s.kapa(); s.an('TupKay','Y',[(0,-3),(1,-3),(1.8,1),(2.6,-1.5),(3.4,0),(8,0)])
s.yol('M118,92 L134,62 M118,94 L140,84',ek='Stroke="#8FE9D0" StrokeThickness="1.4" StrokeDashArray="2 2.4" Opacity="0.8"')
s.daire(160,56,33,'#23272B'); s.daire(160,56,31,CEL); s.daire(160,56,28,'#0F3A41')
for i,(x,y,r) in enumerate(((146,44,6),(176,66,7),(150,74,5),(173,40,4.4))):
    ad=f'Hu{i}'; s.ac(ad); s.daire(x,y,r,'#1F6B73'); s.daire(x-1,y-1,r*.4,'#4FA7B0'); s.kapa(); s.an(ad+'Kay','X',[(0,0),(2.4,4*(-1)**i),(5.2,-3*(-1)**i),(8,0)]); s.an(ad+'Kay','Y',[(0,0),(3,-3*(-1)**i),(6,3*(-1)**i),(8,0)])
s.ac('Net',mer=(160,57)); bocek(s,'Bo',160,57,1.25); s.kapa(); gorun(s,'Net',[(0,.12),(1.4,.12),(2,.5),(2.6,.25),(3.4,1),(7.5,1),(8,.12)])
for o in ('ScaleX','ScaleY'): s.an('NetOlc',o,[(0,1.7),(1,1.7),(2,1.15),(2.6,1.4),(3.4,1),(7.5,1),(8,1.7)])
s.ac('Hed',mer=(160,57)); s.yol('M160,42 A15,15 0 1 1 159.9,42 Z',ek=f'Stroke="{KIR}" StrokeThickness="2.6"'); s.kapa(); gorun(s,'Hed',[(0,0),(3.7,0),(3.9,1),(7.5,1),(7.9,0),(8,0)])
for o in ('ScaleX','ScaleY'): s.an('HedOlc',o,[(0,1.7),(3.7,1.7),(4.2,1),(4.8,1.12),(5.4,1),(6,1.12),(6.6,1),(8,1)])
doktor(s,[(0,9),(3.4,11),(4,-6),(5,-4),(6.4,7),(8,9)],[(0,1),(1.6,1),(1.7,.1),(1.8,1),(3.9,1),(4,.1),(4.1,1),(8,1)]); boru(s)
K=yumusak([(0,(99,86)),(1,(99,83)),(1.8,(99,88)),(2.6,(99,84)),(3.4,(99,86)),(4.1,(86,60)),(6.4,(86,60)),(7.4,(99,86)),(8,(99,86))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); el(s,TEN,TENK); s.cizgi([(0,-3),(3,-8)],TENK,4.8); s.cizgi([(0,-2),(3,-8)],TEN,3.4); s.kapa(); takip(s,'El',K)

s=Sahne('STeshis5',8); zemin(s)
def zipla(s,ad,n):   # n: (sn,x,y) konaklar; arada yay cizer
    X=[];Y=[]
    for (t0,x0,y0),(t1,x1,y1) in zip(n,n[1:]):
        h=0 if (x0,y0)==(x1,y1) else 16
        for i in range(7): q=i/6; X.append((t0+(t1-t0)*q,x0+(x1-x0)*q)); Y.append((t0+(t1-t0)*q,y0+(y1-y0)*q-4*h*q*(1-q)))
    s.an(ad+'Kay','X',X,yum=False); s.an(ad+'Kay','Y',Y,yum=False)
s.ac('Bz'); bocek(s,'Bo',0,0,1.05); s.kapa(); zipla(s,'Bz',[(0,206,128),(.5,180,126),(.8,180,126),(1.2,150,126),(1.55,150,126),(1.95,186,124),(2.4,186,124),(2.8,148,122),(8,148,122)]); gorun(s,'Bz',[(0,1),(3.24,1),(3.25,0),(8,0)]); s.an('BzDon','Angle',[(0,180),(1.6,180),(1.7,0),(2.4,0),(2.5,180),(8,180)],yum=False)
doktor(s,[(0,2),(1.4,8),(1.9,-3),(3.1,9),(4.4,-7),(5.4,-3),(6.6,-6),(8,2)],[(0,1),(2,1),(2.1,.1),(2.2,1),(4.5,1),(4.6,.1),(4.7,1),(8,1)]); boru(s)
K=yumusak([(0,(82,66)),(1.1,(80,60)),(1.5,(101,88)),(1.9,(98,86)),(2.8,(80,58)),(3.2,(102,88)),(3.9,(102,88)),(4.7,(88,72)),(7.2,(88,72)),(8,(82,66))])
kol(s,'Kl',OM,K,**KOLR); s.ac('El'); s.cizgi([(-9,7),(29,-21)],'#23272B',5); s.cizgi([(-9,7),(29,-21)],'#7A5533',3.2)
s.yol('M27,-30 Q34,-6 47,-9 Q58,-12 52,-32 Z','#E8F4F6','Opacity="0.45"'); s.yol('M31,-26 Q38,-12 47,-10 M36,-30 Q42,-16 52,-16 M29,-20 Q40,-22 54,-24 M34,-12 Q44,-15 54,-18',ek='Stroke="#C7CED4" StrokeThickness="0.9"')
s.ac('Yk'); bocek(s,'Bi',42,-17,.9); s.kapa(); gorun(s,'Yk',[(0,0),(3.24,0),(3.25,1),(7.7,1),(8,0)]); s.an('YkKay','X',[(0,0),(3.3,0)]+[(3.4+i*.12,(-1)**i*1.3) for i in range(24)]+[(8,0)],yum=False)
s.yol('M39.5,-41 A13.5,9 -20 1 0 39.6,-41 Z',ek='Stroke="#23272B" StrokeThickness="4.2"'); s.yol('M39.5,-41 A13.5,9 -20 1 0 39.6,-41 Z',ek=f'Stroke="{TUN}" StrokeThickness="2.6"')
el(s,TEN,TENK); s.kapa(); takip(s,'El',K); s.an('ElDon','Angle',[(0,-12),(1.1,-22),(1.5,58),(1.9,56),(2.8,-26),(3.2,58),(3.9,58),(4.7,2),(7.2,2),(8,-12)])
for i,(x,y,t) in enumerate(((112,30,4.7),(150,42,5.1),(120,86,5.5))): yildiz(s,f'Y{i}',x,y,6,[t,t+1.2],'#8FE9D0')

# BAKIM 4: basincli havayla tozu ucurur. 5: kasayi boyar.
s=Sahne('SBakim4',8); zemin(s); tezgah(s); kasa(s,[(0,0),(6,0),(6.2,1),(6.4,.2),(6.6,1),(8,1)])
for x,y in ((135,53),(155,53),(155,102),(135,80)): vida(s,x,y)
random.seed(11)
for i,(x,y,r,t) in enumerate(((132,58,7,1),(146,54,6,1.3),(138,68,8,1.8),(168,62,6.5,2.2),(152,72,7,2.5),(134,84,7,3),(150,92,8,3.4),(170,86,6,3.7),(138,102,7,4.1),(166,102,6.5,4.5))):
    ad=f'Tz{i}'; s.ac(ad); s.daire(x,y,r,'#8A7560',ry=r*.72); s.daire(x-r*.5,y-r*.35,r*.55,'#A18B74'); s.kapa()
    s.an(ad+'Kay','X',[(0,0),(t,0),(t+.9,random.uniform(34,62)),(8,60)]); s.an(ad+'Kay','Y',[(0,0),(t,0),(t+.9,random.uniform(-34,-8)),(8,-30)]); gorun(s,ad,[(0,0),(.35,.95),(t,.95),(t+.9,0),(8,0)])
K=yumusak([(0,(84,90)),(.7,(88,58)),(1.6,(92,54)),(2.6,(90,68)),(3.6,(92,80)),(4.9,(90,94)),(5.6,(84,90)),(8,(84,90))])
s.kutu(80,117,30,17,KIR,7); s.kutu(83,120,24,4,'#E9756D',2); s.daire(87,136,3.6,KOY); s.daire(103,136,3.6,KOY); s.cizgi([(92,117),(92,112)],CELK,3); s.daire(92,110,4.4,'#23272B'); s.daire(92,110,3.2,BEY); s.cizgi([(92,110),(94,108.6)],KIR,1)
usta(s,[(0,2),(1,-3),(2.6,3),(4.4,8),(5.8,-6),(7,-3),(8,2)],[(0,1),(2,1),(2.1,.1),(2.2,1),(5.9,1),(6,.1),(6.1,1),(8,1)])
hortum(s,'Ho',(104,118),K,(-1,6),'#E6B23C',3); kol(s,'Kl',OU,K,**KU)
s.ac('El'); s.cizgi([(0,0),(-1,8)],'#23272B',5); s.kutu(-3,-7,17,6,'#23272B',2); s.kutu(-1,-6,13,4,TUN,1.4); s.cizgi([(14,-4),(24,-4)],CEL,2.6); s.ac('Hv')
for y0,a in ((-4,0),(-6,-9),(-2,5)): s.cizgi([(27,y0),(40,y0+a)],'#DDF3F8',1.8)
s.kapa(); s.an('Hv','Opacity',[(0,0),(.09,.9),(.18,.35),(.27,.9)],.27,yum=False); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K)
s.an('HvOlc','ScaleX',[(0,0),(.8,0),(.81,1),(4.95,1),(4.96,0),(8,0)],yum=False)
for i,(x,y,t) in enumerate(((132,48,5.9),(176,52,6.2),(150,80,6.5),(134,104,6.8))): yildiz(s,f'Y{i}',x,y,7,[t],'#FFFFFF')

s=Sahne('SBakim5',8); zemin(s); tezgah(s)
s.kutu(110,46,40,67,'#23272B',4); s.kutu(112,48,36,63,'#7C858F',2)
for i,(x,r) in enumerate(((112,2),(124,0),(136,2))):
    t=.9+i*1.5; s.ac(f'By{i}',mer=(x+6,48)); s.kutu(x-.2,48,12.4,63,TUN,1); s.kapa(); s.an(f'By{i}Olc','ScaleY',[(0,0),(t,0),(t+1.1,1),(7.7,1),(7.75,0),(8,0)],yum=False)
s.kutu(114,51,3,57,'#FFFFFF',1.5,'Opacity="0.14"'); s.daire(130,60,6,'#23272B'); s.daire(130,60,4.4,'#3A4148'); s+='<Ellipse x:Name="Led" Canvas.Left="127" Canvas.Top="57" Width="6" Height="6" Fill="#4FE0A0" Opacity="0"/>'; gorun(s,'Led',[(0,0),(5.8,0),(6,1),(6.2,.2),(6.4,1),(7.7,1),(7.8,0),(8,0)])
for y in (96,101,106): s.kutu(120,y,20,2,'#23272B',1)
s.kutu(164,95,22,18,'#C7CED4',2); s.kutu(164,100,22,8,TUN); s.daire(175,95,11,'#A9B2BA',ry=3); s.daire(175,95,9,TUNK,ry=2.2); s.yol('M164,95 Q175,76 186,95',ek=f'Stroke="{CELK}" StrokeThickness="1.6"'); s.cizgi([(168,97),(168,103)],TUN,2.4)
usta(s,[(0,4),(1,-5),(2,5),(2.5,-5),(3.5,5),(4,-5),(5,5),(5.8,-6),(7,-3),(8,4)],[(0,1),(2.2,1),(2.3,.1),(2.4,1),(5.8,1),(5.9,.1),(6,1),(8,1)])
Rr=[(0,(76,92))]
for i in range(3): t=.9+i*1.5; x=74+i*12; Rr+=[(t,(x,52)),(t+1.1,(x,107 if i<2 else 104))]
Rr+=[(5.7,(76,92)),(8,(76,92))]; K=yumusak([(t,p) for t,p in Rr]); K=[]
for (t0,p0),(t1,p1) in zip(Rr,Rr[1:]):
    n=9
    for i in range(n): q=i/n; e=q if abs(p0[0]-p1[0])<.1 and p0!=p1 else q*q*(3-2*q); K.append((t0+(t1-t0)*q,(p0[0]+(p1[0]-p0[0])*e,p0[1]+(p1[1]-p0[1])*e)))
K.append((8,(76,92)))
kol(s,'Kl',OU,K,**{**KU,'L1':28,'L2':28}); s.ac('El'); s.cizgi([(-6,0),(30,0)],'#23272B',5); s.cizgi([(-6,0),(14,0)],'#7A5533',3.4); s.cizgi([(14,0),(30,0)],CEL,2.4); s.cizgi([(30,0),(34,0)],CEL,2.4); s.kutu(36,-4.4,16,8.8,'#23272B',4); s.kutu(37,-3.5,14,7,'#F2A65A',3.4); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K)
for i,(x,y,t) in enumerate(((116,42,5.8),(152,58,6.1),(140,90,6.4))): yildiz(s,f'Y{i}',x,y,6.5,[t,t+.9],'#FFFFFF')

# SISTEM 4: salteri indirir, sunucular sirayla yanar. 5: kalkanla internetten gelen bocekleri geri cevirir.
s=Sahne('SSistem4',8); zemin(s); s.kutu(128,24,60,112,'#23272B',4); s.kutu(131,27,54,106,KOY,2)
for i in range(5):
    y=31+i*20; t=2+i*.38; s.kutu(134,y,48,16,CELK,2); s.kutu(137,y+4,20,8,'#23272B',1); s.daire(166,y+8,2.2,'#23272B'); s.daire(174,y+8,2.2,'#23272B')
    s.ac(f'Un{i}'); s.kutu(134,y,48,16,TURK,2); s.kutu(137,y+4,20,8,'#0F3A41',1); s.daire(166,y+8,2.2,'#4FE0A0'); s.ac(f'Lm{i}'); s.daire(174,y+8,2.2,'#FFD166'); s.kapa(); s.an(f'Lm{i}','Opacity',[(0,1),(.2+i*.07,.2),(.45+i*.05,1)],.5+i*.09,yum=False)
    s.ac(f'Cb{i}',mer=(138,y+8)); s.kutu(138,y+6,18,4,'#19C2CE',1); s.kapa(); s.an(f'Cb{i}Olc','ScaleX',[(0,.3),(.5,.95),(.9,.45),(1.4,.8),(1.7,.3)],1.7+i*.13); s.kapa(); gorun(s,f'Un{i}',[(0,0),(t,0),(t+.08,1),(t+.16,.3),(t+.26,1),(7.1,1),(7.4,0),(8,0)])
PV=(108,82); LV=22; s.yol('M112,96 Q118,122 131,118',ek='Stroke="#15171A" StrokeThickness="4.4"'); s.yol('M112,96 Q118,122 131,118',ek=f'Stroke="{TUN}" StrokeThickness="2.6"'); s.kutu(101,64,16,36,'#23272B',3); s.kutu(103,66,12,32,CEL,2); s.kutu(107.4,69,3.4,26,'#23272B',1.6); s.daire(112.4,70,1.6,'#4FE0A0'); s.daire(112.4,94,1.6,KIR)
AC=[(0,-50),(1,-50),(1.75,48),(6.2,48),(7,-50),(8,-50)]; G=[]
for (t0,a0),(t1,a1) in zip(AC,AC[1:]):
    n=1 if a0==a1 else 8
    for i in range(n): q=i/n; G.append((t0+(t1-t0)*q,a0+(a1-a0)*q*q*(3-2*q)))
G.append((8,-50)); uc4=lambda a:(PV[0]-LV*math.cos(math.radians(a)),PV[1]+LV*math.sin(math.radians(a)))
teknisyen(s,[(0,-4),(1,-6),(1.8,8),(2.8,-3),(4,-9),(5.6,-4),(6.6,4),(8,-4)],[(0,1),(2.6,1),(2.7,.1),(2.8,1),(5,1),(5.1,.1),(5.2,1),(8,1)],[(44,72),(35,88),(41,102)])
s.ac('Sl',mer=PV); s.cizgi([PV,(PV[0]-LV,PV[1])],'#23272B',6); s.cizgi([PV,(PV[0]-LV,PV[1])],'#C7CED4',3.6); s.daire(PV[0]-LV,PV[1],5.4,KIR); s.kapa(); s.daire(*PV,3.6,'#23272B'); s.an('SlDon','Angle',[(t,-a) for t,a in G],yum=False)
K=[(t,uc4(a)) for t,a in G]; kol(s,'Kl',OT,K,**KT); s.ac('El'); el(s,TUN,TUNK); s.kapa(); takip(s,'El',K)
for i,(x,y,t) in enumerate(((120,58,1.8),(118,104,1.9),(194,30,4.3),(122,30,4.6))): yildiz(s,f'Y{i}',x,y,6,[t])

s=Sahne('SSistem5',8); zemin(s); s.daire(174,56,21,'#23272B'); s.daire(174,56,19.4,TURK)
s.ac('Me',mer=(174,56)); s.yol('M174,37 A9,19 0 1 0 174,75 A9,19 0 1 0 174,37 M154.6,56 H193.4 M157.5,46 H190.5 M157.5,66 H190.5 M174,37 V75',ek='Stroke="#8FE9D0" StrokeThickness="1.3"'); s.kapa(); s.an('MeOlc','ScaleX',[(0,1),(4,.86),(8,1)])
cp=[]
for i,(t,y0,y1) in enumerate(((.5,58,78),(2.7,50,72),(4.9,62,84))):
    ad=f'Bc{i}'; s.ac(ad); bocek(s,f'Bo{i}',0,0,1); s.kapa(); X=[];Y=[];n=6; ca=t+.95; cp.append(ca)
    X=[(0,164),(t,164),(ca,117),(ca+.9,208),(8,208)]; Y=[(0,y0),(t,y0)]+[(t+.95*q/n,y0+(y1-y0)*q/n) for q in range(1,n+1)]+[(ca+.9*q/n,y1-4*34*(q/n)*(1-q/n)+40*(q/n)) for q in range(1,n+1)]+[(8,y1+40)]
    s.an(ad+'Kay','X',X,yum=False); s.an(ad+'Kay','Y',Y,yum=False); s.an(ad+'Don','Angle',[(0,180),(ca,180),(ca+.9,720),(8,720)],yum=False); gorun(s,ad,[(0,0),(t,0),(t+.15,1),(ca+.7,1),(ca+.9,0),(8,0)])
teknisyen(s,[(0,2)]+[(c+d,a) for c in cp for d,a in ((-.4,6),(.05,-5),(.5,3))]+[(6.9,-7),(8,2)],[(0,1)]+[(c+d,a) for c in cp for d,a in ((-.1,1),(0,.15),(.15,1))]+[(8,1)],[(44,72),(35,88),(41,102)])
K=yumusak([(0,(88,80))]+[(c+d,p) for c in cp for d,p in ((-.45,(88,80)),(-.02,(94,78)),(.12,(85,80)),(.5,(88,80)))]+[(8,(88,80))])
kol(s,'Kl',OT,K,**KT); s.ac('El'); el(s,TUN,TUNK); s.yol('M12,-28 L28,-21 V2 Q28,20 12,30 Q-4,20 -4,2 V-21 Z','#23272B',f'Stroke="#23272B" StrokeThickness="3" StrokeLineJoin="Round"'); s.yol('M12,-28 L28,-21 V2 Q28,20 12,30 Q-4,20 -4,2 V-21 Z',TUR); s.yol('M12,-28 L28,-21 V2 Q28,20 12,30 Z',TURK); s.yol('M12,-22 L23,-17 V2 Q23,15 12,23 Q1,15 1,2 V-17 Z',ek='Stroke="#8FE9D0" StrokeThickness="1.6"'); s.cizgi([(5,0),(10,6),(19,-7)],BEY,4); s.kapa(); takip(s,'El',K)
for i,c in enumerate(cp): yildiz(s,f'Y{i}',116,(78,72,84)[i],10,[c-.05])

# EL SALLAMA: tiklanan isci kullaniciya doner ve konusur; konusma balonu acik kaldikca yinelenir.
def selam(ad,kisi,om,kollar,renk,koyu):
    s=Sahne(ad,4.8); s.on=True; zemin(s); s+='<Canvas><Canvas.RenderTransform><TranslateTransform X="38"/></Canvas.RenderTransform>'
    kisi(s); ox=om[0]-64
    K=yumusak([(0,(95+ox,43))]+[(.35+i*.35,((80 if i%2==0 else 95)+ox,(35 if i%2==0 else 43))) for i in range(8)]+[(3.5,(82+ox,90)),(4.3,(82+ox,90)),(4.8,(95+ox,43))])
    kol(s,'Kl',om,K,bk=1,**kollar); s.ac('El')
    for x,y in ((-6.5,-8.5),(-2.4,-11.5),(2,-11.5),(6,-9)): s.cizgi([(x*.35,-2),(x,y)],koyu,4.6)
    s.cizgi([(3,1),(9.5,-3)],koyu,4.6)
    for x,y in ((-6.5,-8.5),(-2.4,-11.5),(2,-11.5),(6,-9)): s.cizgi([(x*.35,-2),(x,y)],renk,3.2)
    s.cizgi([(3,1),(9.5,-3)],renk,3.2); el(s,renk,koyu,5.6); s.kapa(); takip(s,'El',K); s.an('ElDon','Angle',[(0,18)]+[(.35+i*.35,-14 if i%2==0 else 18) for i in range(8)]+[(3.5,150),(4.3,150),(4.8,18)])
    s.kapa()
    for i,d in enumerate(('M154,28 Q160,36 158,46','M160,24 Q168,35 165,49')): s.ac(f'Iz{i}'); s.yol(d,ek=f'Stroke="{TUN}" StrokeThickness="2.2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"'); s.kapa(); gorun(s,f'Iz{i}',[(0,.9)]+[(.35+j*.35,(.1 if j%2==0 else .9)) for j in range(8)]+[(3.1,0),(4.6,0),(4.8,.9)])
BS=[(0,-6),(.7,5),(1.4,-5),(2.1,5),(2.8,-4),(3.6,2),(4.8,-6)]; GS=[(0,1),(1.6,1),(1.7,.1),(1.8,1),(3.6,1),(3.7,.1),(3.8,1),(4.8,1)]
selam('SelamDoktor',lambda s:(doktor(s,BS,GS),boru(s)),OM,KOLR,TEN,TENK)
selam('SelamUsta',lambda s:usta(s,BS,GS),OU,KU,TUN,TUNK)
selam('SelamTeknisyen',lambda s:teknisyen(s,BS,GS,[(44,72),(35,88),(41,102)]),OT,KT,TUN,TUNK)

import os
os.makedirs('Sahneler',exist_ok=True)
for x in SAHNELER:
    y=x.yaz().replace('<Viewbox ','<Viewbox xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" ',1).replace(' Visibility="Collapsed"','',1)
    open(f'Sahneler/{x.ad}.xaml','w',encoding='utf-8').write(y); print(x.ad,len(y)//1024,'KB')
