package com.mediturno.backend.pases;

import com.mediturno.backend.common.busqueda.FiltrosBusqueda;
import com.mediturno.backend.common.dto.CriteriosBusquedaDTO;
import com.mediturno.backend.consultas.model.Consulta;
import com.mediturno.backend.consultas.repository.ConsultaRepository;
import com.mediturno.backend.especialidades.model.Especialidad;
import com.mediturno.backend.especialidades.repository.EspecialidadRepository;
import com.mediturno.backend.pases.dto.EmitirPaseDTO;
import com.mediturno.backend.pases.dto.PaseResponseDTO;
import com.mediturno.backend.pases.dto.ReconsultaDTO;
import com.mediturno.backend.pases.model.EstadoPase;
import com.mediturno.backend.pases.model.Pase;
import com.mediturno.backend.pases.model.VigenciaPase;
import com.mediturno.backend.pases.repository.PaseRepository;
import jakarta.persistence.criteria.Predicate;
import java.time.Clock;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * Lógica de negocio de: CU-8, CU-24, CU-25, CU-27.
 * La verificación de pases para CU-8 y la búsqueda de pases emitidos (CU-27) están implementadas;
 * CU-25 (reconsulta) es un pase a la misma especialidad.
 */
@Service
public class PaseService {
    
    private final PaseRepository paseRepository;
    private final Clock reloj;
    
    // Agregamos los repositorios necesarios para el CU-24
    private final ConsultaRepository consultaRepository;
    private final EspecialidadRepository especialidadRepository;

    // Actualizamos el constructor para inyectarlos (Spring lo hará automáticamente)
    public PaseService(PaseRepository paseRepository, Clock reloj, 
                       ConsultaRepository consultaRepository, 
                       EspecialidadRepository especialidadRepository) {
        this.paseRepository = paseRepository;
        this.reloj = reloj;
        this.consultaRepository = consultaRepository;
        this.especialidadRepository = especialidadRepository;
    }

    /** CU-24. El destino no puede ser la especialidad de la consulta (para eso está la reconsulta, CU-25). */
    @Transactional
    public PaseResponseDTO emitirPase(Long idMedico, Long idConsulta, EmitirPaseDTO datos) {
        return emitir(idMedico, idConsulta, datos.especialidadDestino(), false);
    }

    private PaseResponseDTO emitir(Long idMedico, Long idConsulta, String codigoDestino, boolean mismaEspecialidad) {
        // 1. Buscar la consulta de origen
        Consulta consulta = consultaRepository.findById(idConsulta)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "La consulta no existe"));

        // 2. Validar que el médico que intenta emitir el pase sea el mismo que realizó la consulta
        if (!consulta.getMedico().getIdUsuario().equals(idMedico)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "No tiene autorización para operar sobre esta consulta");
        }

        // 3. Validar que la especialidad de destino exista y esté activa
        Especialidad destino = especialidadRepository.findById(codigoDestino)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Especialidad de destino no encontrada"));
        
        // Asumo que el estado viene como "ACTIVO" en String o Enum. Uso toString() por seguridad para evitar conflictos.
        if (!"ACTIVO".equals(destino.getEstado().toString())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "La especialidad de destino no está disponible");
        }

        // 4. Determinar especialidad de origen navegando el modelo
        Especialidad especialidadOrigen = consulta.getReserva().getOcurrenciaTurno().getTurnoSemanal().getEspecialidad();

        if (!mismaEspecialidad && destino.getCodigo().equals(especialidadOrigen.getCodigo())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "La especialidad de destino debe ser distinta de la especialidad de la consulta. Para volver a la misma use la reconsulta");
        }
        if (tienePaseVigente(consulta.getPaciente().getIdUsuario(), destino.getCodigo())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "El paciente ya tiene un pase vigente a esa especialidad");
        }

        // 5. Crear el Pase utilizando el 'reloj' del equipo para la fecha
        LocalDateTime ahora = LocalDateTime.now(reloj);
        Pase pase = new Pase();
        pase.setPaciente(consulta.getPaciente());
        pase.setConsulta(consulta);
        pase.setEspecialidadOrigen(especialidadOrigen);
        pase.setEspecialidadDestino(destino);
        pase.setFechaEmision(ahora);
        pase.setPaseEstado(EstadoPase.VIGENTE);

        Pase paseGuardado = paseRepository.save(pase);

        // 6. Calcular la vigencia con la utilidad que ya crearon tus compañeros
        LocalDateTime vigenciaCalculada = VigenciaPase.MAXIMA.vencimiento(paseGuardado.getFechaEmision());
        // 7. Retornar DTO
        return new PaseResponseDTO(
                paseGuardado.getIdPase(),
                paseGuardado.getConsulta().getIdConsulta(),
                paseGuardado.getEspecialidadOrigen().getCodigo(),   // <-- Agrega .getCodigo()
                paseGuardado.getEspecialidadDestino().getCodigo(),  // <-- Agrega .getCodigo()
                paseGuardado.getFechaEmision(),
                vigenciaCalculada,
                paseGuardado.getPaseEstado(),
                paseGuardado.getPaciente().nombreCompleto()
        );
    }

    /**
     * CU-25. Una reconsulta es un pase a la misma especialidad de la consulta: el médico autoriza al paciente a volver a
     * reservar en esa especialidad (aunque exija pase previo) durante 60 días, con las mismas reglas de CU-24 (consulta propia,
     * especialidad activa, sin reserva automática). No lleva datos: la especialidad sale de la consulta.
     * Se registra como un pase más, así que CU-8 y CU-27 lo tratan igual. Cualquier médico de esa especialidad sirve para
     * reservar (el pase no guarda a qué médico se habilitó).
     */
    @Transactional
    public PaseResponseDTO habilitarReconsulta(Long idMedico, Long idConsulta, ReconsultaDTO datos) {
        Consulta consulta = consultaRepository.findById(idConsulta)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "La consulta no existe"));
        String especialidad = consulta.getReserva().getOcurrenciaTurno().getTurnoSemanal().getEspecialidad().getCodigo();
        return emitir(idMedico, idConsulta, especialidad, true);
    }

    /** CU-27. Devuelve únicamente los pases emitidos por el médico autenticado. */
    @Transactional(readOnly = true)
    public List<PaseResponseDTO> buscarPasesEmitidos(Long idMedico, CriteriosBusquedaDTO criterios) {
        if (criterios.fechaDesde() != null && criterios.fechaHasta() != null
                && criterios.fechaDesde().isAfter(criterios.fechaHasta())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "El período indicado no es válido.");
        }
        if (criterios.ordenarPor() != null && !criterios.ordenarPor().isBlank()
                && !criterios.ordenarPor().trim().equalsIgnoreCase("fecha")) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "El ordenamiento debe ser por fecha.");
        }

        EstadoPase estado = FiltrosBusqueda.interpretarEstado(EstadoPase.class, criterios.estado());
        LocalDateTime desde = criterios.fechaDesde() == null ? null : criterios.fechaDesde().atStartOfDay();
        LocalDateTime hasta = criterios.fechaHasta() == null ? null
            : criterios.fechaHasta().atTime(23, 59, 59, 999_999_999);
        String codigoEspecialidad = criterios.codigoEspecialidad() == null || criterios.codigoEspecialidad().isBlank()
            ? null : criterios.codigoEspecialidad().trim();
        // Un pase VIGENTE con más de 60 días es un pase vencido aunque la tarea programada todavía no lo haya marcado.
        LocalDateTime limiteVigencia = LocalDateTime.now(reloj).minusDays(VigenciaPase.MAXIMA.getDias());
        Sort.Direction direccion = Boolean.FALSE.equals(criterios.descendente()) ? Sort.Direction.ASC : Sort.Direction.DESC;

        Specification<Pase> filtros = (pase, consulta, cb) -> {
            List<Predicate> condiciones = new ArrayList<>();
            condiciones.add(cb.equal(pase.get("consulta").get("medico").get("idUsuario"), idMedico));
            if (desde != null) {
                condiciones.add(cb.greaterThanOrEqualTo(pase.get("fechaEmision"), desde));
            }
            if (hasta != null) {
                condiciones.add(cb.lessThanOrEqualTo(pase.get("fechaEmision"), hasta));
            }
            if (codigoEspecialidad != null) {
                condiciones.add(cb.equal(pase.get("especialidadDestino").get("codigo"), codigoEspecialidad));
            }
            if (estado == EstadoPase.VIGENTE) {
                condiciones.add(cb.equal(pase.get("paseEstado"), EstadoPase.VIGENTE));
                condiciones.add(cb.greaterThanOrEqualTo(pase.get("fechaEmision"), limiteVigencia));
            } else if (estado == EstadoPase.VENCIDO) {
                condiciones.add(cb.or(cb.equal(pase.get("paseEstado"), EstadoPase.VENCIDO),
                    cb.and(cb.equal(pase.get("paseEstado"), EstadoPase.VIGENTE),
                        cb.lessThan(pase.get("fechaEmision"), limiteVigencia))));
            } else if (estado != null) {
                condiciones.add(cb.equal(pase.get("paseEstado"), estado));
            }
            Predicate textoPaciente = FiltrosBusqueda.coincidenciasDePersona(pase.join("paciente"), cb, criterios.texto());
            if (textoPaciente != null) {
                condiciones.add(textoPaciente);
            }
            return cb.and(condiciones.toArray(Predicate[]::new));
        };

        return paseRepository.findAll(filtros, Sort.by(direccion, "fechaEmision")
                .and(Sort.by(Sort.Direction.DESC, "idPase")))
            .stream()
            .map(this::convertirAPaseResponseDTO)
            .toList();
    }

    /** Tarea programada: los pases VIGENTE con más de 60 días pasan a VENCIDO. Devuelve cuántos. Es segura de repetir. */
    @Transactional
    public int marcarVencidos() {
        return paseRepository.vencerEmitidosAntesDe(LocalDateTime.now(reloj).minusDays(VigenciaPase.MAXIMA.getDias()));
    }

    private PaseResponseDTO convertirAPaseResponseDTO(Pase pase) {
        LocalDateTime vencimiento = VigenciaPase.MAXIMA.vencimiento(pase.getFechaEmision());
        EstadoPase estado = pase.getPaseEstado() == EstadoPase.VIGENTE && vencimiento.isBefore(LocalDateTime.now(reloj))
            ? EstadoPase.VENCIDO : pase.getPaseEstado();
        return new PaseResponseDTO(pase.getIdPase(), pase.getConsulta().getIdConsulta(),
            pase.getEspecialidadOrigen().getCodigo(), pase.getEspecialidadDestino().getCodigo(),
            pase.getFechaEmision(), vencimiento, estado,
            pase.getPaciente().nombreCompleto());
    }

    /** CU-8. Uso interno (lo usan TurnoSemanalService y ReservaService al validar una reserva). */
    public boolean tienePaseVigente(Long idPaciente, String codigoEspecialidad) {
        return !pasesVigentes(idPaciente, codigoEspecialidad).isEmpty();
    }

    private List<Pase> pasesVigentes(Long idPaciente, String codigoEspecialidad) {
        LocalDateTime ahora = LocalDateTime.now(reloj);
        return paseRepository.buscarPorPacienteEspecialidadYEstado(
                idPaciente, codigoEspecialidad, EstadoPase.VIGENTE, ahora.minusDays(VigenciaPase.MAXIMA.getDias()), ahora);
    }

    /** Bloquea y vincula el pase dentro de la transacción de reserva. */
    @Transactional(propagation = Propagation.MANDATORY)
    public Pase obtenerPaseParaReserva(Long idPaciente, String codigoEspecialidad) {
        for (Pase candidato : pasesVigentes(idPaciente, codigoEspecialidad)) {
            Pase pase = paseRepository.buscarConLock(candidato.getIdPase()).orElseThrow();
            LocalDateTime ahora = LocalDateTime.now(reloj);
            if (pase.getPaseEstado() == EstadoPase.VIGENTE
                    && !pase.getFechaEmision().isAfter(ahora)
                    && !VigenciaPase.MAXIMA.vencimiento(pase.getFechaEmision()).isBefore(ahora)) {
                return pase;
            }
        }
        throw new ResponseStatusException(HttpStatus.FORBIDDEN,
                "No posee un pase o habilitación de reconsulta vigente para esta especialidad");
    }
}
