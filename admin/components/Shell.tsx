'use client';
import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';
import {
  LayoutDashboard, Users, Building2, UserRound, EyeOff, Briefcase, FileText, GitBranch, Video, CircleDot,
  ShieldAlert, Wallet, Receipt, Coins, Rocket, Tags, Globe2, KeyRound, ScrollText, Hourglass, Search, Moon, Sun, LogOut, Menu,
  BadgeCheck, LineChart, ShieldCheck,
} from 'lucide-react';
import { useAdmin } from './AdminProvider';
import Logo from './Logo';

type Item = { href: string; label: string; icon: React.ComponentType<{ size?: number }>; perm: string };
const GRUPOS: { titulo: string; items: Item[] }[] = [
  { titulo: 'General', items: [
    { href: '/', label: 'Dashboard', icon: LayoutDashboard, perm: 'dashboard' },
    { href: '/analytics/', label: 'Analytics', icon: LineChart, perm: 'analytics_ver' },
  ] },
  { titulo: 'Personas', items: [
    { href: '/usuarios/', label: 'Usuarios', icon: Users, perm: 'usuarios_ver' },
    { href: '/empresas/', label: 'Empresas', icon: Building2, perm: 'usuarios_ver' },
    { href: '/candidatos/', label: 'Candidatos', icon: UserRound, perm: 'usuarios_ver' },
    { href: '/confidenciales/', label: 'Confidenciales', icon: EyeOff, perm: 'usuarios_ver' },
    { href: '/headhunters/', label: 'Headhunters', icon: BadgeCheck, perm: 'usuarios_ver' },
    { href: '/verificaciones/', label: 'Verificaciones', icon: ShieldCheck, perm: 'verificar' },
  ] },
  { titulo: 'Trabajo', items: [
    { href: '/vacantes/', label: 'Vacantes', icon: Briefcase, perm: 'vacantes_ver' },
    { href: '/postulaciones/', label: 'Postulaciones', icon: GitBranch, perm: 'vacantes_ver' },
  ] },
  { titulo: 'Contenido', items: [
    { href: '/videos/', label: 'Videos', icon: Video, perm: 'contenido_ver' },
    { href: '/historias/', label: 'Historias', icon: CircleDot, perm: 'contenido_ver' },
    { href: '/moderacion/', label: 'Moderación', icon: ShieldAlert, perm: 'moderar' },
  ] },
  { titulo: 'Dinero', items: [
    { href: '/finanzas/', label: 'Finanzas', icon: Wallet, perm: 'finanzas_ver' },
    { href: '/pagos/', label: 'Pagos', icon: Receipt, perm: 'finanzas_ver' },
    { href: '/creditos/', label: 'Créditos', icon: Coins, perm: 'finanzas_ver' },
    { href: '/boosts/', label: 'Destacate (boosts)', icon: Rocket, perm: 'finanzas_ver' },
    { href: '/precios/', label: 'Precios y planes', icon: Tags, perm: 'finanzas_ver' },
  ] },
  { titulo: 'Plataforma', items: [
    { href: '/geografia/', label: 'Geografía', icon: Globe2, perm: 'geo_ver' },
    { href: '/administradores/', label: 'Administradores', icon: KeyRound, perm: 'admins_gestionar' },
    { href: '/auditoria/', label: 'Auditoría', icon: ScrollText, perm: 'auditoria_ver' },
    { href: '/proximos/', label: 'Próximos módulos', icon: Hourglass, perm: 'dashboard' },
  ] },
];

const ROLES: Record<string, string> = {
  super_admin: 'Super Admin', operaciones: 'Operaciones', finanzas: 'Finanzas', moderador: 'Moderación',
  soporte: 'Soporte', marketing: 'Marketing', tecnico: 'Técnico', analista: 'Analista',
};
export const rolNombre = (r: string) => ROLES[r] ?? r;

export default function Shell({ children }: { children: React.ReactNode }) {
  const { who, can, salir } = useAdmin();
  const path = usePathname();
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [q, setQ] = useState('');
  const [dark, setDark] = useState(false);

  useEffect(() => {
    const saved = localStorage.getItem('mploya-admin-theme');
    const d = saved ? saved === 'dark' : window.matchMedia('(prefers-color-scheme: dark)').matches;
    setDark(d); document.documentElement.dataset.theme = d ? 'dark' : 'light';
  }, []);
  useEffect(() => setOpen(false), [path]);

  const tema = () => {
    const d = !dark; setDark(d);
    document.documentElement.dataset.theme = d ? 'dark' : 'light';
    localStorage.setItem('mploya-admin-theme', d ? 'dark' : 'light');
  };
  const buscar = (e: React.FormEvent) => { e.preventDefault(); if (q.trim()) router.push(`/usuarios/?q=${encodeURIComponent(q.trim())}`); };
  const activo = (href: string) => (href === '/' ? path === '/' : path.startsWith(href));

  return (
    <div className="app">
      <aside className={`side${open ? ' open' : ''}`} aria-label="Menú del panel">
        <div className="brand"><Logo /> Mploya <small>Admin</small></div>
        {GRUPOS.map((g) => {
          const items = g.items.filter((i) => can(i.perm));
          if (!items.length) return null;
          return (
            <nav key={g.titulo} className="navgroup" aria-label={g.titulo}>
              <span>{g.titulo}</span>
              {items.map((i) => (
                <Link key={i.href} href={i.href} className={`navlink${activo(i.href) ? ' on' : ''}`} aria-current={activo(i.href) ? 'page' : undefined}>
                  <i.icon /> {i.label}
                </Link>
              ))}
            </nav>
          );
        })}
      </aside>
      <div className="main">
        <header className="top">
          <button className="iconbtn menu-btn" onClick={() => setOpen(!open)} aria-label="Abrir menú"><Menu /></button>
          {can('usuarios_ver') && (
            <form className="search" onSubmit={buscar} role="search">
              <Search />
              <input placeholder="Buscar usuario por nombre, email, ciudad o ID" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Buscar usuarios" />
            </form>
          )}
          <div className="spacer" />
          <button className="iconbtn" onClick={tema} aria-label={dark ? 'Modo claro' : 'Modo oscuro'}>{dark ? <Sun /> : <Moon />}</button>
          <div className="who">
            <div style={{ textAlign: 'right', lineHeight: 1.25 }}>
              <b>{who.name ?? 'Admin'}</b>
              <div className="muted small role">{rolNombre(who.role!)}</div>
            </div>
            <button className="iconbtn" onClick={salir} aria-label="Cerrar sesión" title="Cerrar sesión"><LogOut /></button>
          </div>
        </header>
        <main className="content">{children}</main>
      </div>
    </div>
  );
}
