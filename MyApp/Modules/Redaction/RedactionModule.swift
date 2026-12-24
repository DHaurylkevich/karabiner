struct RedactionModule: ModuleContainer {
    let items: [ any MenuItem] = [RedactionButton()]
    
//    init(service: RedactionService = RedactionService()){
//        items = [RedactionButton(service: service.redaction)]
//    }
}
