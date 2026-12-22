"""Renders the Cobra Mk III, Coriolis station and planet for the app icon, from the game's own ship data.

    blender -b -P tools/app_icon/render_cobra.py -- DIR
    python3 tools/app_icon/compose_icon.py DIR

The second step adds the sky and writes assets/AppIcon_artwork.png. It needs numpy, scipy and Pillow.
"""
import bpy,bmesh,sys,math,os
from mathutils import Matrix,Vector
out=sys.argv[-1]
V=[(32,0,76),(-32,0,76),(0,26,24),(-120,-3,-8),(120,-3,-8),(-88,16,-40),(88,16,-40),(-128,-8,-40),(128,-8,-40),(0,26,-40),(-32,-24,-40),(32,-24,-40)]
F=[(0,1,2),(0,2,6,4),(1,2,5,3),(2,6,9,5),(4,6,8),(3,5,7),(1,0,11,10),(0,4,8,11),(1,3,7,10),(5,9,6,8,11,10,7)]
E=[(0,2),(1,2),(0,1),(0,4),(4,6),(2,6),(2,5),(3,5),(1,3),(6,9),(5,9),(4,8),(6,8),(5,7),(3,7),(1,10),(10,11),(0,11),(8,11),(7,10)]
P=lambda v:Vector((v[0]/100,v[2]/100,v[1]/100))
def mat(name,col,metal=0,rough=.5,em=None,es=0):
    m=bpy.data.materials.new(name);m.use_nodes=True;b=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value=(*col,1);b.inputs['Metallic'].default_value=metal;b.inputs['Roughness'].default_value=rough
    if em:b.inputs['Emission Color'].default_value=(*em,1);b.inputs['Emission Strength'].default_value=es
    return m
def plated(name,c1,c2,mort,scale,coord='Object',metal=.55,rough=.36):
    m=mat(name,c1,metal,rough);t=m.node_tree;b=next(n for n in t.nodes if n.type=='BSDF_PRINCIPLED')
    tc=t.nodes.new('ShaderNodeTexCoord');br=t.nodes.new('ShaderNodeTexBrick');br.inputs['Color1'].default_value=(*c1,1);br.inputs['Color2'].default_value=(*c2,1);br.inputs['Mortar'].default_value=(*mort,1)
    br.inputs['Scale'].default_value=scale;br.inputs['Mortar Size'].default_value=.006;br.inputs['Mortar Smooth'].default_value=.1;br.inputs['Brick Width'].default_value=.62;br.inputs['Row Height'].default_value=.34
    t.links.new(tc.outputs[coord],br.inputs['Vector']);t.links.new(br.outputs['Color'],b.inputs['Base Color'])
    bp=t.nodes.new('ShaderNodeBump');bp.inputs['Strength'].default_value=.35;bp.inputs['Distance'].default_value=.01;bp.invert=True;t.links.new(br.outputs['Fac'],bp.inputs['Height']);t.links.new(bp.outputs['Normal'],b.inputs['Normal']);return m
def obj(name,verts,faces,m,parent=None):
    me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);me.materials.append(m);o.parent=parent
    bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();return o
def tube(a,b,r,m,parent):
    d=b-a;bpy.ops.mesh.primitive_cylinder_add(vertices=12,radius=r,depth=d.length,location=(a+b)/2);o=bpy.context.object;o.rotation_mode='QUATERNION';o.rotation_quaternion=d.to_track_quat('Z','Y');o.data.materials.append(m);o.parent=parent;return o
def patch(pts,lift,m,parent,n=None):
    pts=[Vector(p) for p in pts];n=(pts[1]-pts[0]).cross(pts[2]-pts[0]).normalized()
    if n.z<0:n=-n
    return obj('patch',[p+n*lift for p in pts],[tuple(range(len(pts)))],m,parent)
def scene(var):
    bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene
    hull=plated('hull',(.66,.67,.70),(.50,.51,.55),(.05,.055,.07),1.25,metal=.35,rough=.34);dark=mat('dark',(.03,.035,.045),.6,.45);trim=mat('trim',(.78,.07,.01),.1,.4)
    glass=mat('glass',(.01,.05,.09),.5,.05,(.05,.55,.8),.28);eng=mat('eng',(0,0,0),0,.5,(.30,.80,1),2.6);rim=mat('rim',(.35,.38,.44),.9,.25)
    line=mat('edge',(.90,.92,.96),.7,.22)
    root=bpy.data.objects.new('ship',None);S.collection.objects.link(root)
    h=obj('hull',[P(v) for v in V],F,hull,root);bv=h.modifiers.new('b','BEVEL');bv.width=.012;bv.segments=3;bv.limit_method='ANGLE'
    for a,b in E: tube(P(V[a]),P(V[b]),.006,line,root)
    # canopy: the front triangle's window, split by a frame
    n0,n1,t=P(V[0]),P(V[1]),P(V[2]);mid=(n0+n1)/2
    f=lambda u,v:(n1.lerp(n0,u)).lerp(t,v)
    patch([f(.16,.20),f(.47,.20),f(.46,.62),f(.27,.62)],.012,glass,root);patch([f(.53,.20),f(.84,.20),f(.73,.62),f(.54,.62)],.012,glass,root)
    for s in (1,-1):
        X=lambda x,y,z:P((s*x,y,z))
        a,b,c,d=X(*V[0]),P(V[2]),X(*V[6]),X(*V[4])     # upper wing quad: 0,2,6,4
        g=lambda u,v:(a.lerp(d,u)).lerp(b.lerp(c,u),v)
        patch([g(.50,.06),g(.62,.06),g(.62,.86),g(.50,.80)],.006,trim,root);patch([g(.66,.06),g(.69,.06),g(.69,.88),g(.66,.86)],.006,trim,root)
        q=lambda u,v:P(V[2]).lerp(X(*V[6]),u).lerp(P(V[9]).lerp(X(*V[6]),u),v)
        patch([q(.12,.35),q(.42,.35),q(.42,.8),q(.12,.8)],.008,dark,root)
        for k in range(4): tube(q(.14,.42+.1*k)+Vector((0,0,.012)),q(.40,.42+.1*k)+Vector((0,0,.012)),.006,rim,root)
    # engines on the stern: two main, each a rimmed oval
    for x in (-22,22):
        for r_,m,y in ((1.0,rim,-.402),(.84,dark,-.425),(.70,eng,-.43)):
            bpy.ops.mesh.primitive_cylinder_add(vertices=64,radius=.135*r_,depth=.05,location=(x/100,y,-.02),rotation=(math.pi/2,0,0));o=bpy.context.object;o.scale=(1.25,1,1);o.data.materials.append(m);o.parent=root
    for x in (-72,72):
        for r_,m,y in ((1.0,rim,-.402),(.72,eng,-.41)):
            bpy.ops.mesh.primitive_cylinder_add(vertices=48,radius=.05*r_,depth=.04,location=(x/100,y,.02),rotation=(math.pi/2,0,0));o=bpy.context.object;o.data.materials.append(m);o.parent=root
    tube(P((0,0,76)),P((0,0,94)),.014,rim,root)
    R=lambda d,a:Matrix.Rotation(math.radians(d),4,a)
    if var=='A': root.matrix_world=Matrix.Translation((.07,0,-.10))@R(20,'Y')@R(44,'X')@R(180+24,'Z')@Matrix.Scale(1.08,4)
    else: root.matrix_world=Matrix.Translation((-.06,0,-.08))@R(-17,'Y')@R(40,'X')@R(-24,'Z')@Matrix.Scale(1.05,4)
    # Coriolis station
    st=bpy.data.objects.new('st',None);S.collection.objects.link(st);sm=plated('sm',(.42,.45,.52),(.39,.42,.49),(.22,.24,.30),1.0,metal=.4,rough=.5)
    pv=[(a,b,0) for a in(-1,1) for b in(-1,1)]+[(a,0,b) for a in(-1,1) for b in(-1,1)]+[(0,a,b) for a in(-1,1) for b in(-1,1)]
    bm=bmesh.new();[bm.verts.new(v) for v in pv];bmesh.ops.convex_hull(bm,input=bm.verts);bmesh.ops.dissolve_limit(bm,angle_limit=.02,verts=bm.verts,edges=bm.edges)
    es=[(e.verts[0].co.copy(),e.verts[1].co.copy()) for e in bm.edges];me=bpy.data.meshes.new('cor');bm.to_mesh(me);bm.free();me.materials.append(sm);co=bpy.data.objects.new('cor',me);S.collection.objects.link(co);co.parent=st
    for a,b in es: tube(a,b,.022,line if var=='B' else rim,st)
    glow=mat('slot',(0,0,0),0,.5,(1,.72,.30),5)
    for sx,sz,y,m in ((.36,.15,-1.004,glow),(.30,.095,-1.012,dark)): obj('slot',[(-sx,y,-sz),(sx,y,-sz),(sx,y,sz),(-sx,y,sz)],[(0,1,2,3)],m,st)
    st.matrix_world=Matrix.Translation((-.98,2.2,1.05))@R(-20,'Y')@R(24,'X')@R(24,'Z')@Matrix.Scale(.34,4)
    # planet
    pm=mat('planet',(.1,.35,.8),0,.75);t=pm.node_tree;b=next(n for n in t.nodes if n.type=='BSDF_PRINCIPLED');no=t.nodes.new('ShaderNodeTexNoise');no.inputs['Scale'].default_value=1.5;no.inputs['Detail'].default_value=9;no.inputs['Distortion'].default_value=.25
    cr=t.nodes.new('ShaderNodeValToRGB');el=cr.color_ramp.elements;el[0].position=.36;el[0].color=(.01,.06,.24,1);el[1].position=.68;el[1].color=(.50,.66,.80,1);e=el.new(.50);e.color=(.03,.17,.46,1)
    tc=t.nodes.new('ShaderNodeTexCoord');mp=t.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(.8,.8,2.6);t.links.new(tc.outputs['Object'],mp.inputs['Vector']);t.links.new(mp.outputs['Vector'],no.inputs['Vector']);t.links.new(no.outputs[0],cr.inputs[0]);t.links.new(cr.outputs[0],b.inputs['Base Color'])
    bpy.ops.mesh.primitive_uv_sphere_add(segments=128,ring_count=64,radius=2.35,location=(2.35,6,-2.75));bpy.ops.object.shade_smooth();bpy.context.object.data.materials.append(pm);bpy.context.object.rotation_euler=(.3,.35,0)
    for o in S.objects:
        if o.parent: o.visible_shadow=False
    def sun(rot,e,c,ang=.05):
        l=bpy.data.lights.new('s','SUN');l.energy=e;l.color=c;l.angle=ang;o=bpy.data.objects.new('s',l);S.collection.objects.link(o);o.rotation_euler=[math.radians(a) for a in rot]
    sun((38,0,-52),3.6,(1,.95,.86));sun((75,0,60),.5,(.45,.65,1),.4);sun((-150,0,0),.25,(.5,.4,1),.4)
    w=bpy.data.worlds.new('w');S.world=w;w.use_nodes=True;bg=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND');bg.inputs[0].default_value=(.30,.42,.75,1);bg.inputs[1].default_value=.22
    cam=bpy.data.cameras.new('c');cam.lens=71;c=bpy.data.objects.new('c',cam);S.collection.objects.link(c);c.location=(0,-6,0);c.rotation_euler=(math.pi/2,0,0);S.camera=c
    S.render.engine='CYCLES';S.cycles.samples=128;S.cycles.use_denoising=True;S.render.film_transparent=True;S.render.resolution_x=S.render.resolution_y=1024;S.view_settings.view_transform='Standard'
    try:
        p=bpy.context.preferences.addons['cycles'].preferences;p.compute_device_type='METAL';p.get_devices();[setattr(d,'use',True) for d in p.devices];S.cycles.device='GPU'
    except Exception as x:print(x)
    S.render.filepath=out+'/elite_'+var+'_raw.png';S.render.image_settings.file_format='PNG';S.render.image_settings.color_mode='RGBA';bpy.ops.render.render(write_still=True)
scene('B')
