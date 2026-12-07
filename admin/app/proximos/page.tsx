'use client';
import { PageHead, Card } from '@/components/ui';

const FASES: { fase: string; items: [string, string][] }[] = [
  { fase: 'Fase 2: requiere cambios chicos en la app o en el servidor', items: [
    ['Analytics de producto', 'Retención D1/D7/D30, sesiones, pantallas y embudos de registro y compra. Falta que la app registre eventos (la tabla app_events ya existe, pero está vacía).'],
    ['Reproducciones y errores de video', 'Contar reproducciones, tiempo visto y fallas de carga, desde el reproductor de la app.'],
    ['Impresiones del feed y efecto del Destacate', 'Registrar cada vez que un perfil aparece en el feed para medir lo que recibe quien paga.'],
    ['Notificaciones y campañas', 'Mandar push y mails segmentados desde el panel, con consentimiento. La infraestructura de push (send-fcm) y de mails ya existe.'],
    ['Soporte con tickets', 'Convertir el formulario de contacto de mploya.ai en tickets con responsable, prioridad y respuestas guardadas.'],
    ['Cupones y referidos', 'Códigos promocionales con límites. El programa de referidos ya funciona y se puede mostrar.'],
    ['Versiones y mantenimiento', 'Versión mínima, actualización obligatoria y modo mantenimiento. La app tiene que leer esa configuración al abrir.'],
    ['Costos de IA', 'Registrar consumo, latencia y errores de cada llamada a Gemini en las funciones del servidor.'],
    ['Estado de la infraestructura', 'Semáforo de Supabase, Vercel, Agora y dLocal con chequeos reales. Necesita tokens de solo lectura guardados como secretos.'],
    ['Reportes automáticos', 'Resumen diario, semanal y mensual por mail, más exportación a Excel y PDF y un reporte para inversores.'],
    ['Mensajes y videollamadas', 'Métricas agregadas de uso (sin leer conversaciones). El acceso a contenido privado solo con caso de soporte justificado.'],
    ['Verificación de empresas', 'Cola para aprobar las solicitudes de verificación (la tabla company_verifications ya existe).'],
  ] },
  { fase: 'Fase 3: depende de funcionalidades que la app todavía no tiene', items: [
    ['Suscripciones Empresa Standard y Premium', 'Ya están cargadas apagadas en Precios. Falta ofrecerlas en la app y aplicar el radio de 50 km / global.'],
    ['Cobros por Google Play y App Store', 'Validación de recibos en el servidor y conciliación con las tiendas.'],
    ['iOS', 'Aparece en las métricas apenas exista la app.'],
    ['Pagos por chat o videollamada, publicidad', 'No existen como producto hoy.'],
    ['Reembolsos, impuestos y comisiones', 'Flujo de reembolso por dLocal y carga de su liquidación para calcular el neto.'],
    ['Parámetros del algoritmo', 'Hacer configurables los pesos del feed (distancia, relevancia, Destacate) con historial y vuelta atrás.'],
  ] },
];

export default function Proximos() {
  return (
    <>
      <PageHead title="Próximos módulos" desc="Lo que pide el documento del Super Admin y todavía no se puede mostrar con datos reales. Está acá en vez de aparecer como botones que no hacen nada." />
      {FASES.map((f) => (
        <div className="section" key={f.fase}>
          <Card title={f.fase}>
            <div className="stat-list">
              {f.items.map(([t, d]) => (
                <div key={t} className="stat-row" style={{ display: 'grid', gridTemplateColumns: 'minmax(180px, 260px) 1fr', gap: 16 }}>
                  <b>{t}</b><span className="muted">{d}</span>
                </div>
              ))}
            </div>
          </Card>
        </div>
      ))}
    </>
  );
}
